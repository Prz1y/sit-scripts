#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_erase_only_20261014_0900
mkdir -p "$base/before" "$base/work" "$base/completed"
exec > >(tee "$base/terminal_raw.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
[[ $(udevadm info --query=path --name=/dev/sda) == */ata* ]]
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]';then exit 4;fi
if pgrep -x fio >/dev/null;then exit 5;fi
ps3cli /c1 show all > "$base/before/controller.txt"
grep -q 'Serial Number *= *P02010060AS14347' "$base/before/controller.txt"
ps3cli /c1 /v1 show all > "$base/before/raid1.txt"
ps3cli /c1 /e65 /s6 show all > "$base/before/target.txt"
grep -q '66JP6XEL' "$base/before/target.txt"
grep -Eq '\|65:6 *\|25 *\|Online *\|1 *\|' "$base/before/raid1.txt"
grep -Eq '\|65:7 *\|26 *\|Online *\|1 *\|' "$base/before/raid1.txt"
ps3cli /c1 /e65 /sall show patrolread > "$base/before/patrol.txt"
! grep -E '\|[0-9]+ *\|In Progress' "$base/before/patrol.txt"
ipmitool sel elist > "$base/before/sel.txt"
ps3cli /c1 show events type=latest count=1 > "$base/before/event_baseline.txt"
run() { local label=$1;shift;printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n';ps3cli "$@" | tee "$base/work/$label.txt";grep -Eq 'Status *= *Success' "$base/work/$label.txt"; }
run remove_r1 /c1 /v1 del force
run start_erase /c1 /e65 /s6 start erase simple
sleep 10
run erase_running /c1 /e65 /s6 show erase
grep -q '|In Progress' "$base/work/erase_running.txt"
date -Is > "$base/start.txt"
echo 'NEW_PHYSICAL_ERASE_RUNNING=YES'