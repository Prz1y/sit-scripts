#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/rb_io_20261022
mkdir -p "$base"
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if tmux has-session -t rbfio 2>/dev/null || tmux has-session -t rbwatch 2>/dev/null; then
  echo STOP_TMUX_EXISTS; exit 42
fi
for spec in "0 RB_R1" "1 RB_R5" "2 RB_R10"; do
  set -- $spec
  ps3cli /c1 /v$1 show all 2>/dev/null | grep -q "$2" || { echo "STOP_MISSING_VD $1 $2"; exit 42; }
done
echo VD_CHECK_OK

for spec in "R1 /dev/sdb" "R5 /dev/sdc" "R10 /dev/sdd"; do
  set -- $spec
  mnt=$(lsblk -nr -o MOUNTPOINTS "$2" | tr -d '[:space:]')
  [ -z "$mnt" ] || { echo "STOP_MOUNTED $2"; exit 42; }
  cat > "$base/run_fio_$1.sh" <<EOF
#!/bin/bash
export LC_ALL=C
fio --name=rb_$1 --filename=$2 --direct=1 --ioengine=libaio --rw=randrw --rwmixread=70 --bs=128k --iodepth=16 --size=16GiB --time_based --runtime=86400 --log_avg_msec=1000 --write_bw_log=$base/rb_$1 --write_iops_log=$base/rb_$1 --output=$base/rb_$1.json --output-format=json
echo "FIO_EXIT=\$? end=\$(date +%F_%T)" > "$base/rb_$1.exit"
EOF
  chmod +x "$base/run_fio_$1.sh"
done
echo RUNNERS_WRITTEN

snap() { awk '$3=="sdb"||$3=="sdc"||$3=="sdd"{print $3,$6,$10}' /proc/diskstats; }
snap > "$base/diskstats_t0.txt"

tmux new-session -d -s rbfio -n R1 "$base/run_fio_R1.sh"
tmux new-window -d -t rbfio -n R5 "$base/run_fio_R5.sh"
tmux new-window -d -t rbfio -n R10 "$base/run_fio_R10.sh"
sleep 15
pgrep -ax fio | tee "$base/fio_pids.txt"
n=$(pgrep -cx fio || true)
echo "FIO_COUNT=$n"
if [ "$n" != "3" ]; then echo STOP_FIO_NOT_3; exit 1; fi
tmux ls

snap > "$base/diskstats_t1.txt"
sleep 6
snap > "$base/diskstats_t2.txt"
echo '--- diskstats delta t1->t2 (sectors) ---'
awk 'NR==FNR{a[$1]=$2" "$3;next}{split(a[$1],x," ");printf "%s d_read=%d d_write=%d\n",$1,$2-x[1],$3-x[2]}' "$base/diskstats_t1.txt" "$base/diskstats_t2.txt"
ls -la "$base" | grep -E 'bw|iops' || true

cat > "$base/watch.sh" <<'EOF'
#!/bin/bash
export LC_ALL=C
base=/root/rb_io_20261022
while true; do
  ts=$(date +%F_%T)
  fion=$(pgrep -cx fio 2>/dev/null || echo 0)
  vdl=$(ps3cli /c1 /vall show all 2>/dev/null | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+' | awk -F'|' '{printf "%s:%s:%s ",$2,$3,$4}')
  pdraw=$(ps3cli /c1 /e65 /sall show 2>/dev/null | grep -E '^[[:space:]]*\|65:')
  pdl=$(echo "$pdraw" | awk -F'|' '{gsub(/ /,"");printf "%s:%s ",$2,$4}')
  reb=""
  rbslot=$(echo "$pdraw" | awk -F'|' '{gsub(/ /,"");if($4=="Rblld")print $2}' | head -1)
  if [ -n "$rbslot" ]; then
    s=${rbslot##*:}
    reb=$(ps3cli /c1 /e65 /s$s show rebuild 2>/dev/null | grep -iE 'progress|left|time|status' | tr '\n' ';' | cut -c1-220)
  fi
  dm=$(dmesg 2>/dev/null | wc -l)
  if command -v ipmitool >/dev/null 2>&1; then sel=$(ipmitool sel elist 2>/dev/null | wc -l); else sel=noipmi; fi
  echo "$ts fio=$fion dm=$dm sel=$sel VD[$vdl] PD[$pdl] REB[$reb]" >> "$base/watch.log"
  sleep 20
done
EOF
chmod +x "$base/watch.sh"
tmux new-session -d -s rbwatch "$base/watch.sh"
sleep 2
tmux ls

dmesg > "$base/dmesg_before_pull.txt"
if command -v ipmitool >/dev/null 2>&1; then
  ipmitool sel elist > "$base/sel_before_pull.txt" 2>&1
  echo "SEL_LINES=$(wc -l < "$base/sel_before_pull.txt")"
else
  echo NO_IPMITOOL
fi
ps3cli /c1 show all > "$base/controller_before_pull.txt" 2>&1
echo "CTRL_DUMP_BYTES=$(wc -c < "$base/controller_before_pull.txt")"
for v in 0 1 2; do
  echo "--init v$v--"
  ps3cli /c1 /v$v show init 2>&1 | tail -3
done
ps3cli /c1 /vall show all | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+'
echo BASELINE_DONE
date -Is
