#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_io/baseline
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /v0 show all | tee os_io/baseline/v0.txt
ps3cli /c1 /e65 /sall show | tee os_io/baseline/pds.txt
ps3cli /c1 /e65 /sall show all > os_io/baseline/drives.txt
ps3cli /c1 /e65 /sall show rebuild > os_io/baseline/rebuild.txt
ps3cli /c1 show eghs
ps3cli /c1 show autorebuild
ps3cli /c1 show moveback
ps -eo pid,ppid,comm,args | awk '$3 ~ /^(fio|dd|badblocks|stress-ng)$/ {print}'
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,SERIAL
command -v fio
fio --version
ipmitool sel elist > os_io/baseline/sel.txt
ps3cli /c1 show events type=latest count=60 > os_io/baseline/events.txt
ps3cli /c1 /e65 /sall show moveback > os_io/baseline/moveback.txt
cat /proc/sys/kernel/random/boot_id > os_io/baseline/boot_id.txt
date -Is
