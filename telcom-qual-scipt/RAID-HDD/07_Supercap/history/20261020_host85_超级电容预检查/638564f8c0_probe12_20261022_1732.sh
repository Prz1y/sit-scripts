#!/bin/bash
# 只读探测：确认本机是 10i + 12 盘的机器，并采集当前动态状态。不修改任何配置。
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
run uname -r
run dmidecode -s system-serial-number
run dmidecode -s system-product-name
run dmidecode -s baseboard-product-name
sn=$(dmidecode -s system-serial-number 2>/dev/null | tr -d '\r\n ')
echo "TARGET_SN=$sn"
if [ "$sn" != "QMR805KC0006A" ]; then echo "STOP_IDENTITY_MISMATCH expected=QMR805KC0006A got=$sn"; exit 43; fi

echo '=== pci ==='
run sh -c "lspci -nn | grep -iE 'raid|sas|scsi|linkdata|3250'"
echo '=== driver ==='
run sh -c "lsmod | grep -i ps3stor"
run sh -c "modinfo ps3stor 2>/dev/null | grep -E '^(version|filename)'"
run cat /proc/cmdline

echo '=== controllers ==='
run sh -c "ps3cli /c0 show all"
run sh -c "ps3cli /c1 show all"

echo '=== physical drives (/c1 /e65 /sall) ==='
run sh -c "ps3cli /c1 /e65 /sall show"
run sh -c "ps3cli /c1 /e65 /sall show | grep -cE '^\\|65:'"
run sh -c "ps3cli /c1 /e65 /sall show | grep -E '^\\|65:' | grep -c 'UGood'"

echo '=== virtual drives ==='
run sh -c "ps3cli /c1 /vall show all"
run sh -c "ps3cli /c1 show foreign"

echo '=== background tasks ==='
run sh -c "ps3cli /c1 show rebuild"
run sh -c "ps3cli /c1 show moveback"
run sh -c "ps3cli /c1 show patrolread"
run sh -c "ps3cli /c1 /vall show cc"
run sh -c "ps3cli /c1 /vall show init"
run sh -c "ps3cli /c1 show bootdrive"

echo '=== os block devices ==='
run lsblk -o NAME,SIZE,TYPE,MODEL,SERIAL,MOUNTPOINTS
run sh -c "findmnt -no SOURCE,FSTYPE /"
run sh -c "findmnt -no SOURCE,FSTYPE /boot 2>/dev/null"

echo '=== activity ==='
run sh -c "pgrep -a fio || echo NO_FIO"
run sh -c "pgrep -a diskwatch || echo NO_DISKWATCH"
run sh -c "pgrep -a dd || echo NO_DD"
run sh -c "tmux ls 2>&1 || true"
run sh -c "ps -eo pid,etime,cmd | grep -E 'fio|ps3cli|mem_perf|mlc' | grep -v grep || echo NO_RELATED_PROC"

echo '=== dmesg tail ==='
run sh -c "dmesg --time-format iso 2>/dev/null | tail -10 || dmesg | tail -10"
date -Is
echo PROBE_DONE
