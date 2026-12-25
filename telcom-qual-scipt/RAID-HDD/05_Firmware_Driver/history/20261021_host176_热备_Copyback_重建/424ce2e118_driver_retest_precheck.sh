#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
dmidecode -s system-serial-number
lsmod | awk '$1=="ps3stor"'
modinfo ps3stor | head -20
findmnt -rn -o SOURCE,TARGET
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT
udevadm info --query=path --name=/dev/sda
ps -eo pid,comm,args | awk '$2 ~ /^(fio|dd|badblocks|ps3cli)$/ {print}'
lspci -Dnnk -s 0000:41:00
ps3cli /call show all
ipmitool sel info
