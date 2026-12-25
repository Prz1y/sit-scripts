#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/rb_io_20261022
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
n=$(pgrep -cx fio || true)
[ "$n" = "6" ] || { echo "STOP_FIO_PROCS=$n"; exit 42; }

state() { ps3cli /c1 /e65 /s10 show all 2>/dev/null | grep -E '^[[:space:]]*\|65:' | awk -F'|' '{gsub(/ /,"",$4);print $4}'; }

st=$(state)
echo "SLOT_STATE_NOW=$st"
[ "$st" = "UGood" ] || [ "$st" = "Offline" ] || [ "$st" = "Rebuild" ] || { echo STOP_UNEXPECTED_STATE; exit 1; }

if [ "$st" = "UGood" ]; then
  echo '--- insert dg=2 array=0 row=0 ---'
  ps3cli /c1 /e65 /s10 insert dg=2 array=0 row=0 2>&1 | tail -3
  sleep 3
  st=$(state)
  echo "SLOT_STATE_AFTER_INSERT=$st"
fi

if [ "$st" = "Offline" ]; then
  echo '--- start rebuild ---'
  ps3cli /c1 /e65 /s10 start rebuild 2>&1 | tail -3
  sleep 5
  st=$(state)
  echo "SLOT_STATE_AFTER_START=$st"
fi

echo '=== rebuild progress ==='
ps3cli /c1 /e65 /s10 show rebuild 2>&1 | grep -E '^\|/c1|Progress|Status|Estimated'
echo '=== VD states ==='
ps3cli /c1 /vall show all | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+'
echo '=== controller latest events ==='
ps3cli /c1 show events type=latest count=10 2>&1 | tail -20
echo '=== SEL tail ==='
ipmitool sel elist 2>&1 | tail -4
echo '=== dmesg delta vs before pull ==='
dmesg > "$base/dmesg_tmp_rb.txt"
diff "$base/dmesg_before_pull.txt" "$base/dmesg_tmp_rb.txt" | grep '^>' | tail -10
date -Is
