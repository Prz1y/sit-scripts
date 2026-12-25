#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 show help > baseline/controller_show_help.txt
ps3cli /c1 set help > baseline/controller_set_help.txt
ps3cli /c1 add help > baseline/controller_add_help.txt
ps3cli /c1 show rebuildrate
ps3cli /c1 show preservedcache
for op in init bgi cc; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 /e65 /sall show rebuild
ps3cli /c1 show patrolread
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL,WWN > baseline/lsblk.txt
cat baseline/lsblk.txt
findmnt /
ps -eo pid,ppid,comm,args > baseline/processes.txt
awk '$3 ~ /^(fio|dd|badblocks|fsck|mkfs|stress|stress-ng)$/ {print}' baseline/processes.txt
ipmitool sel elist > baseline/sel.txt
ipmitool lan print 1 | grep -E 'IP Address[[:space:]]*:'
ps3cli /c1 show events type=latest count=100 > baseline/events.txt
ps3cli /c1 /e65 /s14 show all
command -v fio
fio --version
grep -Ei 'RAID Level Supported|Copyback|Serial No.|Serial Number|PCI Address|Rebuild' baseline/controllers.txt
grep -Ei 'copyback|rebuild|spare|autorebuild' baseline/controller*help.txt
