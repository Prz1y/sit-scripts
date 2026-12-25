#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
base=/root/raid10i_manualpull_20261021
mkdir -p "$base/baseline"
date -Is
ps3cli /call show all > "$base/baseline/controllers.txt"
ps3cli /c1 /vall show all > "$base/baseline/volumes.txt"
ps3cli /c3 /vall show all > "$base/baseline/volumes_18i.txt"
ps3cli /c1 /e0 /sall show all > "$base/baseline/drives.txt"
ipmitool sel elist > "$base/baseline/sel.txt"
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN > "$base/baseline/lsblk.txt"
findmnt -rn -o SOURCE,TARGET > "$base/baseline/mounts.txt"
ps3cli /c1 /vall show
ps3cli /c1 /e0 /sall show
ps3cli /c1 show rebuildrate
ps3cli /c1 show patrolread
ps3cli /c1 /e0 /sall show rebuild
for op in init bgi cc; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 /e0 /s2 del hotsparedrive help
ps3cli /c1 /e0 /s2 set jbod help
date -Is
