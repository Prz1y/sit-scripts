#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_prereq_20261020
case_dir=$base/offline_online
exec > >(tee "$case_dir/online_terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
ps3cli /c1 /e0 /s0 show all > "$case_dir/target_before_online.txt"
grep -q 'SN *= *PPH9YBXP' "$case_dir/target_before_online.txt"
grep -Eq '\|0:0 +\|23 +\|Offln' "$case_dir/target_before_online.txt" || grep -Eq '\|0:0 +\|23 +\|Offline' "$case_dir/target_before_online.txt"
run online ps3cli /c1 /e0 /s0 set online force
run restored_vd ps3cli /c1 /v0 show all
grep -Eq '\|0/0 +\|RAID1 +\|Optl' "$case_dir/restored_vd.txt"
run restored_members ps3cli /c1 /e0 /sall show
sleep 3
run sel_after_online ipmitool sel elist
run native_events_after_online ps3cli /c1 show events type=latest count=15
echo ONLINE_OPTIMAL_RESTORED
