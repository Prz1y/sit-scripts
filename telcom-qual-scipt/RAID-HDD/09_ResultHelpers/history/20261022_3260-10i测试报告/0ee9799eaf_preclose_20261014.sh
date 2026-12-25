#!/bin/bash
set -eu
export LC_ALL=C
base=/root/ps3cli_close_20261014_0854
mkdir -p "$base/before" "$base/work" "$base/after"
date -Is > "$base/before/time.txt"
dmidecode -s system-serial-number > "$base/before/serial.txt"
[[ $(cat "$base/before/serial.txt") == QMR805KC0006A ]]
ps3cli /c1 show all > "$base/before/controller.txt"
grep -q 'Serial Number *= *P02010060AS14347' "$base/before/controller.txt"
ps3cli /c1 /vall show all > "$base/before/vds.txt"
ps3cli /c1 /e65 /sall show all > "$base/before/pds.txt"
ps3cli /c1 /e65 /s6 show erase > "$base/before/erase.txt"
ps3cli /c1 /e65 /sall show patrolread > "$base/before/patrol.txt"
ipmitool sel elist > "$base/before/sel.txt"
dmesg --ctime > "$base/before/dmesg.txt"
journalctl -b --no-pager > "$base/before/journal.txt"
uptime -s > "$base/before/boot_time.txt"
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$base/before/lsblk.txt"
findmnt -rn -o SOURCE > "$base/before/mounts.txt"
ps -eo pid,ppid,stat,args > "$base/before/processes.txt"
ps3cli /c1 show events type=latest count=2000 > "$base/before/events.txt"
printf '\nERASE_ABORT_HELP\n';ps3cli /c1 /e65 /s6 abort erase help
printf '\nPATROL_ABORT_HELP\n';ps3cli /c1 abort patrolread help
printf '\nBOOT_TIME\n';cat "$base/before/boot_time.txt"
printf '\nSEL_SYNCFLOOD\n';grep -i -E 'sync|processor|CPU|critical|fatal' "$base/before/sel.txt" || true
printf '\nACTIVE_TEST_PROCESSES\n';pgrep -a -x fio || true