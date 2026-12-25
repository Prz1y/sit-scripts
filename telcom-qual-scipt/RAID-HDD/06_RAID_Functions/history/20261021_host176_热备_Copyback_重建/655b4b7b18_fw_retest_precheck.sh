#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
dmidecode -s system-serial-number
ps -eo pid,comm,args | awk '$2 ~ /^(fio|dd|badblocks|ps3cli|hdparm)$/ {print}'
findmnt -rn -o SOURCE,TARGET
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT
udevadm info --query=path --name=/dev/sda
ps3cli /call show
ps3cli /c1 /e65 /s6 show all
ps3cli /c1 /e65 /s6 show smart
sha256sum /root/disk_fw_hdparm954_20261013_1527/LVGAWHA2.fst
