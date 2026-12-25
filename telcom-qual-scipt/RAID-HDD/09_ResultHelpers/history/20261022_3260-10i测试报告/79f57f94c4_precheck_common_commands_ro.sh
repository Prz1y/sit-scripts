#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
dmidecode -s system-serial-number
ps -eo pid,comm | awk '$2 ~ /^(fio|ps3cli|hdparm|stressapptest|memtester|badblocks)$/ {print;found=1} END {exit found ? 20 : 0}'
findmnt -rn -o SOURCE,TARGET
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
ps3cli /c1 show all
ps3cli /c1 /vall show all
for op in bgi init cc;do ps3cli /c1 /vall show "$op";done
ps3cli /c1 /e65 /s4 set offline help
ps3cli /c1 /e65 /s4 set online help
ps3cli /c1 /e65 /s6 add hotsparedrive help
ps3cli /c1 /e65 /s6 delete hotsparedrive help
ps3cli /c1 /e65 /s4 start locate help
ps3cli /c1 /v0 start locate help
ps3cli /c1 /e65 /s4 abort locate help
ps3cli /c1 show patrolread help
ps3cli /c1 set patrolread help
