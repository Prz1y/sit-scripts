#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
hostname
cat /proc/sys/kernel/random/boot_id
dmidecode -s system-serial-number
command -v ps3cli
ps3cli /call show
ps3cli /c1 show all
ps3cli /c1 /e65 /sall show
ps3cli /c1 /vall show all
ps3cli /c1 show bootdrive
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL
findmnt /
ps -eo pid,ppid,comm,args | awk '$3 ~ /^(fio|dd|badblocks|fsck|mkfs|stress|stress-ng)$/ {print}'
for op in init bgi cc; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 /e65 /sall show rebuild
ps3cli /c1 show patrolread
for p in /sys/class/scsi_generic/sg*; do echo "SG=$(basename "$p") PATH=$(readlink -f "$p/device") BLOCK=$(ls "$p/device/block" 2>/dev/null | tr '\n' ' ')"; done
