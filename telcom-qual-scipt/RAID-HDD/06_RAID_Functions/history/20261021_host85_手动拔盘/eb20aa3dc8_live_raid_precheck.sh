#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
printf '\n=== HOST ===\n'
hostname
dmidecode -s system-serial-number
printf '\n=== PROCESSES ===\n'
pgrep -a -x fio || true
pgrep -a -x dd || true
printf '\n=== MOUNTS/DISKS ===\n'
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
findmnt -rn -o SOURCE,TARGET
printf '\n=== CONTROLLERS ===\n'
ps3cli /call show all
printf '\n=== C1 VDS ===\n'
ps3cli /c1 /vall show all
printf '\n=== C1 PDS ===\n'
ps3cli /c1 /eall /sall show all
printf '\n=== C1 TASKS ===\n'
ps3cli /c1 /eall /sall show rebuild
printf '\n=== C1 EVENTS ===\n'
ps3cli /c1 show events type=latest count=10
printf '\n=== C3 VDS ===\n'
ps3cli /c3 /vall show all
printf '\n=== C3 PDS ===\n'
ps3cli /c3 /eall /sall show all
printf '\n=== C3 TASKS ===\n'
ps3cli /c3 /eall /sall show rebuild
date -Is
