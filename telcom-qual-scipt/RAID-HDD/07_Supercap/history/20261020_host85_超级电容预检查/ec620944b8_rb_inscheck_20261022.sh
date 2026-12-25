#!/bin/bash
set -u
export LC_ALL=C
base=/root/rb_io_20261022
date -Is
echo '=== slot 65:4 state ==='
ps3cli /c1 /e65 /s4 show all 2>&1 | grep -E '^[[:space:]]*\|65:|State|SN ' | head -8
echo '=== VD states ==='
ps3cli /c1 /vall show all | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+'
echo '=== rebuild progress 65:4 ==='
ps3cli /c1 /e65 /s4 show rebuild 2>&1 | tail -10
echo '=== controller events tail ==='
ps3cli /c1 show events 2>&1 | tail -12
echo '=== fio alive ==='
pgrep -cx fio
echo '=== dmesg delta vs before ==='
dmesg > "$base/dmesg_tmp_ins.txt"
diff "$base/dmesg_before_pull.txt" "$base/dmesg_tmp_ins.txt" | grep '^>' | tail -20
echo '=== SEL tail ==='
ipmitool sel elist 2>&1 | tail -8
echo '=== watch.log tail ==='
tail -4 "$base/watch.log"
date -Is
