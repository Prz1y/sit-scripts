#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_close_20261014_0854
exec > >(tee "$base/terminal_raw.txt") 2>&1
trap 'rc=$?;echo "$rc" > "$base/exit.txt";date -Is > "$base/end.txt"' EXIT
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
[[ $(udevadm info --query=path --name=/dev/sda) == */ata* ]]
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]';then exit 4;fi
if pgrep -x fio >/dev/null;then exit 5;fi
run() {
 local label=$1;shift
 printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n'
 ps3cli "$@" | tee "$base/work/$label.txt"
 grep -Eq 'Status *= *Success' "$base/work/$label.txt"
}
run abort_physical_erase /c1 /e65 /s6 abort erase
sleep 3
run physical_erase_stopped /c1 /e65 /s6 show erase
grep -q 'Not in Progress' "$base/work/physical_erase_stopped.txt"
run abort_existing_patrol /c1 abort patrolread
sleep 3
run patrol_stopped /c1 /e65 /sall show patrolread
! grep -E '\|[0-9]+ *\|In Progress' "$base/work/patrol_stopped.txt"
# Prove native start/query/abort function without waiting for a full media scan.
run start_patrol /c1 start patrolread
sleep 10
run patrol_started_controller /c1 show patrolread
run patrol_started_drives /c1 /e65 /sall show patrolread
run stop_test_patrol /c1 abort patrolread
sleep 3
run patrol_final /c1 /e65 /sall show patrolread
run restore_slot7_ug /c1 /e65 /s7 set good force
ps3cli /c1 /e65 /s6 show all > "$base/work/slot6_before_restore.txt"
ps3cli /c1 /e65 /s7 show all > "$base/work/slot7_before_restore.txt"
grep -Eq '\|65:6 *\|25 *\|UGood *\|' "$base/work/slot6_before_restore.txt"
grep -Eq '\|65:7 *\|26 *\|UGood *\|' "$base/work/slot7_before_restore.txt"
run restore_r1 /c1 add vd r1 drives=65:6-7 size=22351GB name=RAID1 pdcache=off WT nora strip=64 SectorSize=512
run restore_r1_autobgi /c1 /v1 set autobgi=off
run final_vds /c1 /vall show all
run final_pds /c1 /e65 /sall show all
run final_autobgi /c1 /vall show autobgi
for op in bgi init cc;do ps3cli /c1 /vall show "$op" > "$base/after/$op.txt";done
ps3cli /c1 /e65 /s6 show erase > "$base/after/erase.txt"
ps3cli /c1 /e65 /sall show patrolread > "$base/after/patrol.txt"
ipmitool sel elist > "$base/after/sel.txt"
dmesg --ctime > "$base/after/dmesg.txt"
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$base/after/lsblk.txt"
echo 'LONG_COMMAND_FUNCTION_CLOSED=YES'