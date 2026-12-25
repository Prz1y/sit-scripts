#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_prereq_20261020
mkdir -p "$base/baseline"
exec > >(tee "$base/baseline/precheck.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
date -Is
if ps -eo pid,comm | awk '$2 ~ /^(fio|badblocks|memtester|stressapptest|ps3cli)$/ {print; found=1} END {exit !found}'; then echo STOP_ACTIVE_WORKLOAD; exit 42; fi
tmux ls || true
findmnt -rn -o SOURCE,TARGET
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
swapon --show
cat /proc/mdstat
for p in /sys/class/block/*/holders; do printf '%s: ' "$p"; printf '%s\n' "$p"/*; done
ps3cli /call show
ps3cli /c1 show all | tee "$base/baseline/controller.txt"
ps3cli /c1 /vall show all | tee "$base/baseline/vds.txt"
ps3cli /c1 /e0 /sall show all | tee "$base/baseline/pds.txt"
for op in init bgi cc; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 /e0 /sall show erase
ps3cli /c1 /e0 /sall show rebuild
ps3cli /c1 show patrolread | tee "$base/baseline/pr.txt"
ps3cli /c3 /vall show all > "$base/baseline/excluded_18i.txt"
ipmitool sel elist | tee "$base/baseline/sel.txt"
ipmitool lan print
ps3cli /c1 show events type=latest count=15 > "$base/baseline/events.txt"
command -v lsof || true
command -v fuser || true
command -v udevadm || true
find /opt /usr/local /root -maxdepth 3 -type f \( -iname '*ps3*pdf' -o -iname '*ps3*doc*' -o -iname '*ps3*tar*' -o -iname '*ps3*zip' -o -iname '*ps3*log*' \) -printf '%p\n' 2>/dev/null | head -n 35
