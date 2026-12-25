#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
ps3cli /c1 /vall show all
ps3cli /c1 /e0 /sall show
ps3cli /c1 /e0 /sall show rebuild
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
ps3cli /c1 add vd help
