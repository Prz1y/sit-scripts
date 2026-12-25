#!/usr/bin/env bash
set -eu
date -Is
serial=$(dmidecode -s system-serial-number)
printf 'SYSTEM_SERIAL=%s\n' "$serial"
[[ "$serial" == QMR805KC0006A ]] || exit 3
printf '\nACTIVE_WORKLOADS\n'
ps -eo pid,comm,args | awk '$2 ~ /^(fio|stressapptest|memtester|badblocks|recordstoreperf|ps3cli)$/ {print}'
printf '\nBLOCK_DEVICES\n'
lsblk -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINTS,MODEL,SERIAL
findmnt -rn -o SOURCE,TARGET
swapon --show
printf '\nCONTROLLERS\n'
ps3cli /call show
ps3cli /c1 show all
ps3cli /c1 /vall show all
ps3cli /c1 /e65 /sall show all
printf '\nBACKGROUND_OPERATIONS\n'
ps3cli /c1 /vall show bgi
ps3cli /c1 /vall show init
ps3cli /c1 /vall show cc
