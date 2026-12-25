#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p baseline
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is | tee baseline/time.txt
dmidecode -s system-serial-number
ps3cli /call show all > baseline/controllers.txt
ps3cli /c1 /vall show all > baseline/volumes.txt
ps3cli /c1 /e65 /sall show all > baseline/drives.txt
ps3cli /c1 /vall show
ps3cli /c1 /e65 /sall show
ps3cli /c1 show bootdrive
ps3cli /c1 show copyback
ps3cli /c1 show rebuildrate
ps3cli /c1 show autorebuild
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
ps3cli /c1 set help > baseline/controller_set_help.txt
ps3cli /c1 add help > baseline/controller_add_help.txt
ps3cli /c1 /e65 /s14 show all
command -v fio
fio --version
rg 'RAID Level Supported|Copyback|Serial No.|PCI Address|Rebuild' baseline/controllers.txt || grep -E 'RAID Level Supported|Copyback|Serial No.|PCI Address|Rebuild' baseline/controllers.txt
