#!/bin/bash
# R054 NVMe FW upgrade/downgrade WITH IO - 10 full rounds x 4 disks (parallel per disk, barrier per round)
# Case row 54. FW bins: U4A00003 (UI8030V1_FW_1105) / U4A00004 (UI8030V1_FW_1107), /root/fw/
# FW sequence per R53-proven drive behavior: fw-download -> commit -a 0 -> fw-log check -> commit -a 2
#   -> nvme reset (activation) -> verify fr. Reset happens UNDER live fio; impact measured & logged.
# Per round per disk: format(-n 0xffffffff -s 0) -> seq write 2 passes (bs=1M j1 QD32 full disk)
#   -> fio randwrite 4k j4 QD32 500s log_avg_ms=500 (+120s: UPGRADE 03->04 under IO)
#   -> fio randread  4k j4 QD32 500s (+120s: DOWNGRADE 04->03 under IO)
# Start: one-time set all disks to 03 (no IO). End: restore 04 all disks + verify by SN.
# SMOKE=1: 1 disk, 1 round, precondition size=4g, fio runtime=60, FW ops full.
set -u
FW03=/root/fw/UI8030V1_FW_1105_U4A00003.bin
FW04=/root/fw/UI8030V1_FW_1107_U4A00004.bin
BASE=/root/ctc64t/r054
mkdir -p "$BASE"
SUMMARY="$BASE/summary_r054.csv"
STATE="$BASE/state.txt"
echo "ts,sn,round,phase,result,detail" > "$SUMMARY"
echo "init" > "$STATE"
say(){ echo "[$(date '+%F %T')] $*" | tee -a "$BASE/run.log"; }
row(){ echo "$(date '+%F %T'),$1,$2,$3,$4,$5" >> "$SUMMARY"; }

declare -A SN_BDF=( [100301028269100003]="6d:00.0" [100301028269100004]="6e:00.0" \
                    [100301028269100001]="a9:00.0" [100301028269100002]="aa:00.0" )
SN_ORDER=(100301028269100003 100301028269100004 100301028269100001 100301028269100002)
declare -A SN_SLOT=( [100301028269100003]=29 [100301028269100004]=30 [100301028269100001]=39 [100301028269100002]=40 )

resolve_ctrl(){ # $1=SN -> /dev/nvmeX
  local sn=$1 d s
  for d in /dev/nvme[0-9]; do
    [ -c "$d" ] || continue
    s=$(nvme list 2>/dev/null | awk -v dev="${d}n1" '$1==dev{print $2}')
    [ "$s" = "$sn" ] && { echo "$d"; return 0; }
  done
  return 1
}
resolve_ns(){ local c; c=$(resolve_ctrl "$1") && echo "${c}n1"; }
fr_of(){ nvme id-ctrl "$(resolve_ctrl "$1")" 2>/dev/null | awk -F': *' '/^fr *:/{gsub(/ /,"",$2); print $2}'; }

fw_to(){ # $1=SN $2=bin path $3=label(up/down) $4=logfile $5=expected_fr
  local sn=$1 bin=$2 lbl=$3 lg=$4 exp=$5 c rc
  mkdir -p "$(dirname "$lg")"
  c=$(resolve_ctrl "$sn") || return 9
  {
    echo "=== $(date '+%F %T') $lbl start dev=$c bin=$(basename $bin) sha=$(sha256sum $bin | cut -c1-16)"
  } >> "$lg"
  nvme fw-download "$c" -f "$bin" >> "$lg" 2>&1 || return 2
  nvme fw-commit "$c" -a 0 >> "$lg" 2>&1 || return 3
  nvme fw-log "$c" >> "$lg" 2>&1
  nvme fw-commit "$c" -a 2 >> "$lg" 2>&1 || return 4
  nvme reset "$c" >> "$lg" 2>&1 || { echo 1 > /sys/bus/pci/rescan; }
  echo "=== $(date '+%F %T') $lbl ops done, waiting device" >> "$lg"
  local i
  for i in $(seq 1 60); do
    sleep 2
    if resolve_ctrl "$sn" >/dev/null 2>&1; then break; fi
  done
  local v; v=$(fr_of "$sn")
  echo "=== $(date '+%F %T') $lbl end fr=$v (expect $exp)" >> "$lg"
  [ -n "$v" ] || return 5
  [ "$v" = "$exp" ] || return 6
}

fio_phase(){ # sn round phase(randwrite|randread) fwbin fwlabel outdir
  local sn=$1 r=$2 ph=$3 bin=$4 lbl=$5 od=$6 dev t0
  mkdir -p "$od"
  dev=$(resolve_ns "$sn") || return 9
  local rw bs=4k
  [ "$ph" = w ] && rw=randwrite || rw=randread
  local rt=500 ; [ "${SMOKE:-0}" = 1 ] && rt=60
  local fwat=120; [ "${SMOKE:-0}" = 1 ] && fwat=15
  ( fio --name=fw_$ph --filename="$dev" --rw=$rw --bs=$bs --numjobs=4 --iodepth=32 \
      --ioengine=libaio --direct=1 --time_based --runtime=$rt --group_reporting \
      --log_avg_ms=500 --write_bw_log=$od/${ph}_bw --write_iops_log=$od/${ph}_iops \
      --write_lat_log=$od/${ph}_lat --output=$od/${ph}_fio.json 2>$od/${ph}_fio.err ) &
  local fp=$!
  say "  [$r/$sn] $ph fio pid=$fp runtime=$rt"
  sleep $fwat
  t0=$(date +%s)
  say "  [$r/$sn] $ph +${fwat}s FW $lbl under IO"
  if fw_to "$sn" "$bin" "$lbl" "$od/${ph}_fw.log" "$([ "$lbl" != "${lbl%%03to04*}" ] && echo U4A00004 || echo U4A00003)"; then fwrc=OK; else fwrc=FAIL; fi
  local fwsec=$(( $(date +%s) - t0 ))
  say "  [$r/$sn] $ph FW $lbl $fwrc in ${fwsec}s; fio alive=$(kill -0 $fp 2>/dev/null && echo yes || echo no)"
  # if fio died from the reset, restart it for the remaining window
  if ! kill -0 "$fp" 2>/dev/null; then
    say "  [$r/$sn] $ph fio interrupted by FW ops, restarting for remainder"
    dev=$(resolve_ns "$sn") || return 9
    local rem=$(( rt - fwat - fwsec )); [ $rem -lt 5 ] && rem=5
    ( fio --name=fw_${ph}_r --filename="$dev" --rw=$rw --bs=$bs --numjobs=4 --iodepth=32 \
        --ioengine=libaio --direct=1 --time_based --runtime=$rem --group_reporting \
        --log_avg_ms=500 --write_bw_log=$od/${ph}_bw2 --write_iops_log=$od/${ph}_iops2 \
        --write_lat_log=$od/${ph}_lat2 --output=$od/${ph}_fio2.json 2>$od/${ph}_fio2.err ) &
    fp=$!
  fi
  wait "$fp" 2>/dev/null; local rc=$?
  row "$sn" "$r" "$ph-io" "$([ $rc -eq 0 ] && echo OK || echo FAIL)" "fio_rc=$rc fw=$fwrc ${fwsec}s"
  return $rc
}

precondition(){ # sn round outdir
  local sn=$1 r=$2 od=$3 c dev i rc1 rc2
  mkdir -p "$od"
  c=$(resolve_ctrl "$sn") || return 9
  say "  [$r/$sn] precondition: format"
  nvme format "$c" -n 0xffffffff -s 0 > "$od/format.log" 2>&1 || return 2
  for i in $(seq 1 30); do sleep 2; resolve_ctrl "$sn" >/dev/null 2>&1 && break; done
  dev=$(resolve_ns "$sn") || return 9
  local sz=""; [ "${SMOKE:-0}" = 1 ] && sz="--size=4g"
  say "  [$r/$sn] precondition: seq write pass1 $(date '+%F %T')"
  fio --name=pre1 --filename="$dev" --rw=write --bs=1024k --numjobs=1 --iodepth=32 \
      --ioengine=libaio --direct=1 $sz --output="$od/pre1.json" 2>"$od/pre1.err"
  rc1=$?
  say "  [$r/$sn] precondition: seq write pass2 $(date '+%F %T')"
  fio --name=pre2 --filename="$dev" --rw=write --bs=1024k --numjobs=1 --iodepth=32 \
      --ioengine=libaio --direct=1 $sz --output="$od/pre2.json" 2>"$od/pre2.err"
  rc2=$?
  row "$sn" "$r" precondition "$([ $rc1 -eq 0 ] && [ $rc2 -eq 0 ] && echo OK || echo FAIL)" "rc=$rc1/$rc2"
}

disk_round(){ # sn round
  local sn=$1 r=$2 od="$BASE/log/${sn}/round${r}" rc=0
  mkdir -p "$od"
  echo "disk $sn round $r" > "$STATE"
  precondition "$sn" "$r" "$od" || rc=1
  [ $rc -eq 0 ] && { fr_of "$sn" > "$od/fr_start.txt"; fio_phase "$sn" "$r" w "$FW04" "upgrade03to04" "$od" || rc=1; }
  [ $rc -eq 0 ] && { fr_of "$sn" > "$od/fr_mid.txt";   fio_phase "$sn" "$r" r "$FW03" "downgrade04to03" "$od" || rc=1; }
  fr_of "$sn" > "$od/fr_end.txt"
  row "$sn" "$r" round "$([ $rc -eq 0 ] && echo OK || echo FAIL)" "fr_end=$(cat $od/fr_end.txt)"
  say "  [$r/$sn] round done rc=$rc fr=$(cat $od/fr_end.txt)"
}

say "=== R054 start smoke=${SMOKE:-0} fw03=$(sha256sum $FW03 | cut -c1-12) fw04=$(sha256sum $FW04 | cut -c1-12) ==="
dmesg -C 2>/dev/null
ipmitool sel list > "$BASE/sel_baseline.txt" 2>&1
for sn in "${SN_ORDER[@]}"; do nvme smart-log "$(resolve_ctrl $sn)" > "$BASE/smart_before_${sn}.log" 2>&1; done

if [ "${SMOKE:-0}" != "1" ]; then
  # one-time: all disks to U4A00003 (rounds upgrade under write-IO, downgrade under read-IO)
  say "one-time baseline: set all disks to U4A00003"
  for sn in "${SN_ORDER[@]}"; do
    v=$(fr_of "$sn")
    if [ "$v" != "U4A00003" ]; then
      fw_to "$sn" "$FW03" "baseline-to-03" "$BASE/log/${sn}/baseline_fw.log" "U4A00003" && row "$sn" 0 base-03 OK "fr=$(fr_of $sn)" || { row "$sn" 0 base-03 FAIL "fr=$(fr_of $sn)"; say "FATAL base set fail $sn"; exit 1; }
    fi
    say "  $sn now fr=$(fr_of $sn)"
  done
fi

DISKS=("${SN_ORDER[@]}"); ROUNDS=10
[ "${SMOKE:-0}" = "1" ] && { DISKS=("${SN_ORDER[0]}"); ROUNDS=1; }
FAILS=0
for r in $(seq 1 $ROUNDS); do
  echo "round $r" > "$STATE"
  say "---- ROUND $r ----"
  pids=()
  for sn in "${DISKS[@]}"; do disk_round "$sn" "$r" & pids+=($!); done
  for p in "${pids[@]}"; do wait "$p" || FAILS=$((FAILS+1)); done
  dmesg > "$BASE/log/dmesg_round${r}.txt" 2>&1
  say "---- ROUND $r complete (cumulative unit-fails: $FAILS) ----"
done

if [ "${SMOKE:-0}" != "1" ]; then
  say "final: restore all disks to U4A00004 + verify by SN"
  for sn in "${SN_ORDER[@]}"; do
    fw_to "$sn" "$FW04" "restore-04" "$BASE/log/${sn}/restore_fw.log" "U4A00004" && row "$sn" fin restore OK "fr=$(fr_of $sn)" || { row "$sn" fin restore FAIL; FAILS=$((FAILS+1)); }
    nvme smart-log "$(resolve_ctrl $sn)" > "$BASE/smart_after_${sn}.log" 2>&1
  done
fi
ipmitool sel list > "$BASE/sel_final.txt" 2>&1
say "=== R054 done FAILS=$FAILS ==="
echo "done FAILS=$FAILS" > "$STATE"
