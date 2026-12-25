#!/bin/bash
set -u
export LC_ALL=C
base=/root/raid10i_item10_os_20261020/oob_s0
mkdir -p "$base"
printf 'CHECKED_AT='; date -Is
ps3cli /c1 /e0 /sall show > "$base/pds_now.txt"
grep -E '^\s+\|0:[0-7]' "$base/pds_now.txt" | head -8
ps3cli /c1 /vall show > "$base/vds_now.txt"
grep -E '^\s+\|[0-9]/[0-9]' "$base/vds_now.txt"
ipmitool sel elist > "$base/sel_now.txt"
diff /root/raid10i_item10_os_20261020/final_verify/sel_final.txt "$base/sel_now.txt" | grep "^>" | head -5
