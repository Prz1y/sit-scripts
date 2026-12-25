#!/bin/bash
# 只读探测：host85 各 Linkdata 控制器与其物理盘数量，用于确认"10i + 12 盘"归属。不修改任何配置。
export LC_ALL=C
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  local rc=0
  "$@" || rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
  return 0
}
date -Is
echo '=== identity ==='
run hostname
run dmidecode -s system-serial-number
sn=$(dmidecode -s system-serial-number 2>/dev/null | tr -d '\r\n ')
echo "TARGET_SN=$sn"
if [ "$sn" != "202511261" ]; then echo "STOP_IDENTITY_MISMATCH expected=202511261 got=$sn"; exit 43; fi

echo '=== pci ==='
run sh -c "lspci -nn | grep -iE 'raid|sas|scsi|linkdata|3250'"
echo '=== controllers ==='
for c in c0 c1 c2 c3; do
  echo "--- /$c ---"
  run sh -c "ps3cli /$c show all"
done

echo '=== pysical drive counts ==='
for c in c0 c1 c2 c3; do
  run sh -c "ps3cli /$c show all | grep -cE '^\\|[0-9]+:[0-9]+'"
done

echo '=== VDs ==='
for c in c0 c1 c2 c3; do
  run sh -c "ps3cli /$c /vall show all"
done
for c in c0 c1 c2 c3; do
  run sh -c "ps3cli /$c show foreign"
  run sh -c "ps3cli /$c show rebuild"
done

echo '=== os block devices ==='
run lsblk -o NAME,SIZE,TYPE,MODEL,SERIAL,MOUNTPOINTS
run sh -c "lsscsi | tail -40"
run sh -c "findmnt -no SOURCE,FSTYPE /"

echo '=== activity ==='
run sh -c "pgrep -a fio || echo NO_FIO"
run sh -c "pgrep -a diskwatch || echo NO_DISKWATCH"
run sh -c "tmux ls 2>&1 || true"
run sh -c "ps -eo pid,etime,cmd | grep -E 'fio|ps3cli|rebuild' | grep -v grep || echo NO_RELATED_PROC"
date -Is
echo PROBE_DONE
