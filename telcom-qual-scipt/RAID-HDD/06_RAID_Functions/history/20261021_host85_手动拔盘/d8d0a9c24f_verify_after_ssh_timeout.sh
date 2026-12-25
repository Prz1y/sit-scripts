#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
ps3cli /c1 show all
ps3cli /c1 /e0 /sall show
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
date -Is
