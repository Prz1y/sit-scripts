#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_bootdrive_jbod_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
dmidecode -s system-serial-number
ps3cli /c1 show all > controller_before.txt
grep -E 'Serial No.|PCI Address|Product Name|Drives Count' controller_before.txt
ps3cli /c1 /v11 show all | tee v11_before.txt
ps3cli /c1 /e65 /s15 show all | tee s15_before.txt
ps3cli /c1 show bootdrive
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL
findmnt /
ps -eo pid,ppid,comm,args | awk '$3 ~ /^(fio|dd|badblocks|fsck|mkfs|stress|stress-ng)$/ {print}'
for op in init bgi cc; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 /e65 /sall show rebuild
ps3cli /c1 show patrolread
for p in /sys/class/scsi_generic/sg*; do echo "SG=$(basename "$p") PATH=$(readlink -f "$p/device") BLOCK=$(ls "$p/device/block" 2>/dev/null | tr '\n' ' ')"; done
