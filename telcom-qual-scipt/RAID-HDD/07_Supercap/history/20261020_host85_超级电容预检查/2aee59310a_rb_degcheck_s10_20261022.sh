#!/bin/bash
set -u
export LC_ALL=C
base=/root/rb_io_20261022
date -Is
echo '=== VD states ==='
ps3cli /c1 /vall show all | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+'
echo '=== slot 65:10 detail ==='
ps3cli /c1 /e65 /s10 show all 2>&1 | grep -E 'State|SN |Media Error|Slot|^[[:space:]]*\|65:' | head -12
echo '=== drive table ==='
ps3cli /c1 /e65 /sall show 2>/dev/null | grep -E '^[[:space:]]*\|65:'
echo '=== missing drives count ==='
ps3cli /c1 show 2>/dev/null | grep -iE 'missing|degraded|needs attention'
echo '=== controller events tail ==='
ps3cli /c1 show events 2>&1 | tail -12
echo '=== fio alive ==='
pgrep -cx fio
pgrep -ax fio | grep -oE 'rb_R[0-9]+' | sort | uniq -c
snap() { awk '$3=="sdb"||$3=="sdc"||$3=="sdd"{print $3,$6,$10}' /proc/diskstats; }
snap > "$base/diskstats_deg1.txt"
sleep 5
snap > "$base/diskstats_deg2.txt"
awk 'NR==FNR{a[$1]=$2" "$3;next}{split(a[$1],x," ");printf "%s d_read=%d d_write=%d\n",$1,$2-x[1],$3-x[2]}' "$base/diskstats_deg1.txt" "$base/diskstats_deg2.txt"
echo '=== dmesg delta ==='
dmesg > "$base/dmesg_after_pull.txt"
old=$(wc -l < "$base/dmesg_before_pull.txt"); new=$(wc -l < "$base/dmesg_after_pull.txt")
echo "DMESG_LINES old=$old new=$new"
diff "$base/dmesg_before_pull.txt" "$base/dmesg_after_pull.txt" | grep '^>' | tail -25
echo '=== SEL delta ==='
ipmitool sel elist > "$base/sel_after_pull.txt" 2>&1
old=$(wc -l < "$base/sel_before_pull.txt"); new=$(wc -l < "$base/sel_after_pull.txt")
echo "SEL_LINES old=$old new=$new"
tail -8 "$base/sel_after_pull.txt"
echo '=== watch.log tail ==='
tail -4 "$base/watch.log"
date -Is
