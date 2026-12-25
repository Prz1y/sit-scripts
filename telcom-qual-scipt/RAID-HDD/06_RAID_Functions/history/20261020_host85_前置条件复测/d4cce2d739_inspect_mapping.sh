#!/bin/bash
set -uo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
date -Is
lsblk -S -o NAME,HCTL,TYPE,VENDOR,MODEL,REV,SERIAL,WWN
udevadm info --query=property --name=/dev/sdf
readlink -f /sys/class/block/sdf/device
for item in vendor model rev state wwid; do printf '%s=' "$item"; cat "/sys/class/block/sdf/device/$item" 2>/dev/null; done
if command -v sg_inq; then sg_inq --page=0x80 /dev/sdf; fi
if command -v smartctl; then smartctl -i /dev/sdf; fi
ps3cli /c1 /e0 /s2 show all
ps3cli /c1 show patrolread help
ps3cli /c1 get config help
ps3cli help
