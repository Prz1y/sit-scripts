#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
dmidecode -s system-serial-number
ps -eo pid,comm | awk '$2 ~ /^(fio|ps3cli|hdparm|stressapptest|memtester|badblocks)$/ {print;found=1} END {exit found ? 20 : 0}'
ps3cli /c1 show all
ps3cli /c1 /vall show all
ps3cli /c1 /vall show autobgi
for op in bgi init cc;do ps3cli /c1 /vall show "$op";done
ps3cli /c1 /e65 /s6 show erase help
ps3cli /c1 /v0 show erase help
ps3cli /c1 /e65 /s6 abort erase help
ps3cli /c1 abort patrolread help
ps3cli /c1 show patrolread
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
