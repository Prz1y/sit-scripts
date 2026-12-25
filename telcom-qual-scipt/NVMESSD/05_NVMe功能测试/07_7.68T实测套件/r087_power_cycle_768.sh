#!/bin/bash
# R087 NVMe independent power cycle - 5 rounds x 4 disks, sequential mixed 7:3 IO
# Case: row 87 SSD测试项. Slots fixed by wiring: 6d:00.0=29 6e:00.0=30 a9:00.0=39 aa:00.0=40
# Device nodes RE-RESOLVED BY SN every phase (names may reshuffle after power cycle).
# SMOKE=1 -> 1 disk (first), 1 round, short timers; not counted as formal rounds.
set -u
BASE=/root/ctc768_reuse_20261102_1540/R087_${RUN_TAG:-formal}
mkdir -p "$BASE/log"
TS=$(date +%Y%m%d_%H%M%S)
SUMMARY="$BASE/summary_r087.csv"
STATE="$BASE/state.txt"
RUNLOG="$BASE/run.log"
echo "ts,disk_sn,slot,round,phase,result,detail" > "$SUMMARY"
echo "init" > "$STATE"
say(){ echo "[$(date '+%F %T')] $*" | tee -a "$RUNLOG"; }
row(){ echo "$(date '+%F %T'),$1,$2,$3,$4,$5,$6" >> "$SUMMARY"; }

declare -A SN_BDF=( [100301026269100001]="6d:00.0" [100301026269100003]="6e:00.0" \
                    [100301026269100004]="a9:00.0" [100301026269100002]="aa:00.0" )
declare -A BDF_SLOT=( [6d:00.0]=29 [6e:00.0]=30 [a9:00.0]=39 [aa:00.0]=40 )

resolve_dev(){ # $1=SN -> echo /dev/nvmeXn1 or empty
  local sn=$1 d s
  for d in /dev/nvme[0-9]n1; do
    [ -b "$d" ] || continue
    s=$(nvme list 2>/dev/null | awk -v dev="$d" '$1==dev{print $2}')
    [ "$s" = "$sn" ] && { echo "$d"; return 0; }
  done
  return 1
}
slot_power_path(){ echo "/sys/bus/pci/slots/${BDF_SLOT[$1]}/power"; }

say "=== R087 start ts=$TS smoke=${SMOKE:-0} ==="
# --- step 2 baseline: smart per disk, dmesg clear, SEL baseline ---
dmesg -C 2>/dev/null
: > "$BASE/dmesg_final.txt"
ipmitool sel list > "$BASE/sel_baseline.txt" 2>&1
say "SEL baseline lines: $(wc -l < "$BASE/sel_baseline.txt")"
for sn in "${!SN_BDF[@]}"; do
  d=$(resolve_dev "$sn") || { say "FATAL: disk $sn not found at baseline"; exit 1; }
  nvme smart-log "$d" > "$BASE/log/smart_before_${sn}.log" 2>&1
done
say "baseline smart saved for ${#SN_BDF[@]} disks"

# --- pciehp workaround: RECORD ONLY. Direct test 2026-10-28 10:47 proved slot power
# holds without poll_mode on this platform (slot29 off 4s->GONE, hold, on->back 1s);
# setting poll_mode was part of the original case note for another ctyunos2 build. ---
PC=/sys/module/pciehp/parameters/pciehp_poll_mode
PV_BEFORE=$(cat "$PC")
PV_AFTER="$PV_BEFORE"
say "pciehp_poll_mode=$PV_BEFORE (unchanged; direct power-hold verified pre-run)"

DISKS=("${!SN_BDF[@]}")
[ "${SMOKE:-0}" = "1" ] && DISKS=("${DISKS[0]}")
ROUNDS=5; [ "${SMOKE:-0}" = "1" ] && ROUNDS=1
IOSETTLE=5; HOLD=5; RESCAN_TO=60; WRSEC=10
[ "${SMOKE:-0}" = "1" ] && { IOSETTLE=5; HOLD=3; RESCAN_TO=30; WRSEC=10; }
FAILS=0
for sn in "${DISKS[@]}"; do
  bdf=${SN_BDF[$sn]}; slot=${BDF_SLOT[$bdf]}
  say "---- disk SN=$sn BDF=$bdf slot=$slot ----"
  echo "disk $sn" > "$STATE"
  for r in $(seq 1 "$ROUNDS"); do
    echo "disk $sn round $r" > "$STATE"
    say "round $r start"
    # step 3: fio sequential mixed 7:3 on target
    dev=$(resolve_dev "$sn") || { say "round $r: target absent before IO start"; row "$sn" "$slot" "$r" precheck FAIL "absent"; FAILS=$((FAILS+1)); break; }
    flog="$BASE/log/fio_${sn}_r${r}.log"
    fio --name=r087 --filename="$dev" --rw=rw --rwmixread=70 --bs=1M --iodepth=32 \
        --numjobs=1 --direct=1 --time_based --runtime=300 --group_reporting \
        --output="$flog" 2>"$flog.err" &
    fpid=$!
    sleep "$IOSETTLE"
    if ! kill -0 "$fpid" 2>/dev/null; then say "round $r: fio died before power-off"; row "$sn" "$slot" "$r" io-start FAIL "fio early exit"; FAILS=$((FAILS+1)); break; fi
    iostat -x 1 2 2>/dev/null | grep -A1 -E "nvme[0-9]n1|Device" > "$BASE/log/iostat_${sn}_r${r}.txt"
    say "round $r: IO running (pid $fpid), powering off slot $slot"
    # step 4: independent power off
    echo 0 > "/sys/bus/pci/slots/$slot/power"
    t_off=$(date +%s)
    poff=$(cat "/sys/bus/pci/slots/$slot/power" 2>/dev/null)
    gone=""
    for i in $(seq 1 15); do
      sleep 1
      if ! lspci -s "$bdf" >/dev/null 2>&1 || [ -z "$(lspci -s "$bdf" 2>/dev/null)" ]; then gone=1; break; fi
    done
    sleep "$HOLD"
    poff2=$(cat "/sys/bus/pci/slots/$slot/power" 2>/dev/null)
    still_gone=$([ -z "$(lspci -s "$bdf" 2>/dev/null)" ] && echo yes || echo no)
    d2=$(resolve_dev "$sn" 2>/dev/null || true)
    fio_rc=""
    for i in $(seq 1 30); do kill -0 "$fpid" 2>/dev/null || break; sleep 1; done
    if kill -0 "$fpid" 2>/dev/null; then kill "$fpid" 2>/dev/null; sleep 2; kill -9 "$fpid" 2>/dev/null; fio_rc=killed; else wait "$fpid" 2>/dev/null; fio_rc=$?; fi
    say "round $r: power=$poff hold5s power=$poff2 still_gone=$still_gone node=$(echo ${d2:-none}) fio_rc=$fio_rc"
    row "$sn" "$slot" "$r" power-off "$([ "$poff2" = "0" ] && [ "$still_gone" = "yes" ] && echo -n OK || echo -n FAIL)" "power=$poff2 gone=$still_gone fio_rc=$fio_rc"
    if [ "$poff2" != "0" ] || [ "$still_gone" != "yes" ]; then
      row "$sn" "$slot" "$r" power-off FAIL "not holding"; FAILS=$((FAILS+1))
      kill "$fpid" 2>/dev/null; sleep 2; kill -9 "$fpid" 2>/dev/null
      # recover: power on anyway
      echo 1 > "/sys/bus/pci/slots/$slot/power" 2>/dev/null
      for i in $(seq 1 30); do sleep 2; resolve_dev "$sn" >/dev/null 2>&1 && break; done
      continue
    fi
    # step 6: power on
    echo 1 > "/sys/bus/pci/slots/$slot/power"
    t_on=$(date +%s)
    back=""
    for i in $(seq 1 "$RESCAN_TO"); do
      sleep 1
      dev2=$(resolve_dev "$sn" 2>/dev/null || true)
      [ -n "$dev2" ] && { back=1; break; }
    done
    if [ -z "$back" ]; then
      say "round $r: NOT back after ${RESCAN_TO}s, forcing pci rescan"
      echo 1 > /sys/bus/pci/rescan
      for i in $(seq 1 30); do sleep 2; dev2=$(resolve_dev "$sn" 2>/dev/null || true); [ -n "$dev2" ] && break; done
    fi
    if [ -z "${dev2:-}" ]; then
      say "round $r: CRITICAL disk $sn NOT back after rescan; aborting this disk"
      row "$sn" "$slot" "$r" power-on FAIL "not back"; FAILS=$((FAILS+1)); break
    fi
    # link check
    lnk=$(lspci -s "$bdf" -vvv 2>/dev/null | grep -m1 "LnkSta:")
    say "round $r: back as $dev2 after $(( $(date +%s) - t_on ))s; $lnk"
    case "$lnk" in *"Speed 32GT/s"*"Width x4"*) linkok=OK;; *) linkok=CHECK;; esac
    row "$sn" "$slot" "$r" power-on "$linkok" "$lnk"
    # smart check
    cw=$(nvme smart-log "$dev2" 2>/dev/null | grep -i critical_warning | awk '{print $NF}')
    # step 7: fio write verify
    wlog="$BASE/log/wverify_${sn}_r${r}.log"
    fio --name=wv --filename="$dev2" --rw=write --bs=128k --iodepth=32 --numjobs=1 \
        --direct=1 --time_based --runtime="$WRSEC" --group_reporting --output-format=json --output="$wlog" 2>"$wlog.err"
    wrc=$?
    wbw=$(python3 - "$wlog" <<'PY' 2>/dev/null || echo 0
import json,sys
try: j=json.load(open(sys.argv[1])); print(j["jobs"][0]["write"]["bw_bytes"]//1024//1024)
except Exception: print(0)
PY
)
    say "round $r: write verify rc=$wrc bw=${wbw}MiB/s critical_warning=$cw"
    row "$sn" "$slot" "$r" write-verify "$([ $wrc -eq 0 ] && [ "${wbw:-0}" -gt 0 ] && echo -n OK || echo -n FAIL)" "rc=$wrc bw=${wbw}MB/s cw=$cw"
    [ $wrc -ne 0 ] && FAILS=$((FAILS+1))
    say "round $r done"
  done
  nvme smart-log "$(resolve_dev "$sn" 2>/dev/null || echo /dev/null)" > "$BASE/log/smart_after_${sn}.log" 2>&1
done
# --- final evidence ---
dmesg > "$BASE/dmesg_final.txt" 2>&1
ipmitool sel list > "$BASE/sel_final.txt" 2>&1
say "SEL final lines: $(wc -l < "$BASE/sel_final.txt") (baseline $(wc -l < "$BASE/sel_baseline.txt"))"
say "=== R087 done FAILS=$FAILS ==="
echo "done FAILS=$FAILS" > "$STATE"
