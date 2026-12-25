#!/bin/bash
set -u
export LC_ALL=C
base=/root/raid10i_item10_os_20261020/oob_s0
printf 'CAPTURED_AT='; date -Is
ps3cli /c1 /e0 /s0 show all > "$base/offline_target.txt"
grep -E '^\s+\|0:0|SN *=' "$base/offline_target.txt" | head -3
ps3cli /c1 /vall show all > "$base/offline_vds.txt"
grep -E '^\s+\|[0-9]/[0-9]' "$base/offline_vds.txt"
ps3cli /c1 /e0 /sall show rebuild > "$base/offline_rebuild.txt"
ipmitool sel elist > "$base/sel_after_offline.txt"
diff /root/raid10i_item10_os_20261020/final_verify/sel_final.txt "$base/sel_after_offline.txt" | grep "^>" 
ps3cli /c1 show events type=latest count=10 > "$base/offline_events.txt"
echo OFFLINE_EVIDENCE_SAVED
