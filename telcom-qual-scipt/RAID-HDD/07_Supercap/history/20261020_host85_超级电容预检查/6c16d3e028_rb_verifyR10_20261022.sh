#!/bin/bash
set -u
export LC_ALL=C
base=/root/rb_io_20261022
date -Is
echo '=== rebuild final state 65:10 ==='
ps3cli /c1 /e65 /s10 show all 2>/dev/null | grep -E '^[[:space:]]*\|65:'
ps3cli /c1 /e65 /s10 show rebuild 2>&1 | grep -E 'Progress|Estimated|^\s*\|/c1'
echo '=== VD states ==='
ps3cli /c1 /vall show all | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+'
echo '=== drive table ==='
ps3cli /c1 /e65 /sall show 2>/dev/null | grep -E '^[[:space:]]*\|65:'
echo '=== stop locate LED (best effort) ==='
ps3cli /c1 /e65 /s10 stop locate 2>&1 | tail -3
echo '=== fio alive ==='
pgrep -cx fio
pgrep -ax fio | grep -oE 'rb_R[0-9]+' | sort | uniq -c
snap() { awk '$3=="sdb"||$3=="sdc"||$3=="sdd"{print $3,$6,$10}' /proc/diskstats; }
snap > "$base/diskstats_v1.txt"; sleep 5; snap > "$base/diskstats_v2.txt"
awk 'NR==FNR{a[$1]=$2" "$3;next}{split(a[$1],x," ");printf "%s d_read=%d d_write=%d\n",$1,$2-x[1],$3-x[2]}' "$base/diskstats_v1.txt" "$base/diskstats_v2.txt"
echo '=== dmesg delta vs before pull ==='
dmesg > "$base/dmesg_after_R10.txt"
diff "$base/dmesg_before_R10rebuild.txt" "$base/dmesg_after_R10.txt" | grep '^>' | tail -12
echo "DMESG_DELTA_LINES=$(diff "$base/dmesg_before_R10rebuild.txt" "$base/dmesg_after_R10.txt" | grep -c '^>')"
echo '=== SEL tail ==='
ipmitool sel elist > "$base/sel_after_R10.txt" 2>&1
echo "SEL_LINES=$(wc -l < "$base/sel_after_R10.txt") (baseline 223)"
tail -6 "$base/sel_after_R10.txt"
echo '=== controller latest events ==='
ps3cli /c1 show events type=latest count=15 2>&1 | tail -25
echo '=== watch.log rebuild window ==='
grep -E 'Rebuild|Dgrd' "$base/watch.log" | head -3
grep -E 'Rebuild|Dgrd' "$base/watch.log" | tail -3
echo '=== bw log continuity ==='
wc -l "$base"/rb_R*_iops.log 2>/dev/null || ls -la "$base" | grep -E '\.log|\.json'
date -Is
