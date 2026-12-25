#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_remaining_20261014
mkdir -p "$base/after"
exec > >(tee "$base/final_terminal_raw.txt") 2>&1
ps3cli /c1 /e65 /s7 set good force | tee "$base/work/restore_jbod_to_ug.txt"
grep -Eq 'Status *= *Success' "$base/work/restore_jbod_to_ug.txt"
ps3cli /c1 /e65 /s7 show all > "$base/after/slot7.txt"
grep -Eq '\|65:7 *\|26 *\|UGood *\|' "$base/after/slot7.txt"
ps3cli /c1 /vall show | tee "$base/after/vds.txt"
ps3cli /c1 /e65 /sall show > "$base/after/pds.txt"
ps3cli /c1 /e65 /sall show patrolread > "$base/after/patrol.txt"
ps3cli /c1 show patrolread > "$base/after/patrol_options.txt"
for name in bgi init cc;do ps3cli /c1 /vall show "$name" > "$base/after/$name.txt";done
ps3cli /c1 /e65 /s6 show erase | tee "$base/after/erase_slot6.txt"
ipmitool sel elist | tee "$base/after/sel.txt"
dmesg --ctime > "$base/after/dmesg.txt"
tmux has-session -t ps3cli_erase_only_20261014
if [[ -f /root/ps3cli_erase_only_20261014_0900/monitor/exit.txt ]];then echo MONITOR_STOPPED;exit 7;fi
printf '\nFINAL_RESTORATION=SUCCESS\n'