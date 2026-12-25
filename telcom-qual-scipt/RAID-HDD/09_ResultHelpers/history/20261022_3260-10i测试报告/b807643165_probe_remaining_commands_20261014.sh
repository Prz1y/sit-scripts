#!/bin/bash
set -eu
export LC_ALL=C
base=/root/ps3cli_remaining_20261014
mkdir -p "$base/before" "$base/work"
date -Is > "$base/before/time.txt"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 show all > "$base/before/controller.txt"
ps3cli /c1 /vall show all > "$base/before/vds.txt"
ps3cli /c1 /e65 /sall show all > "$base/before/pds.txt"
ps3cli /c1 /e65 /s6 show erase
ps3cli /c1 /e65 /sall show patrolread
ipmitool sel elist | tee "$base/before/sel.txt"
printf '\nSTATE_HELP\n'
ps3cli /c1 /e65 /s7 set help
printf '\nERASE_HELP\n'
ps3cli /c1 /e65 /s7 start erase help
printf '\nPATROL_HELP\n'
ps3cli /c1 set patrolread help
ps3cli /c1 /e65 /s7 start help
printf '\nACTIVE_WORKLOAD\n'
pgrep -a -x fio || true
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
printf '\nPD_STATE\n'
ps3cli /c1 /e65 /sall show