#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then echo STOP_FIO_RUNNING; exit 42; fi
base=/root/raid10i_supercap_20261020
mkdir -p "$base/baseline" /home/raid10i_supercap_20261020/cardA
ps3cli /call show all > "$base/baseline/controllers.txt"
ps3cli /c1 /vall show all > "$base/baseline/volumes.txt"
ps3cli /c1 /e65 /sall show all > "$base/baseline/drives_e65.txt"
ipmitool sel elist > "$base/baseline/sel.txt"
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN > "$base/baseline/lsblk.txt"
findmnt -rn -o SOURCE,TARGET > "$base/baseline/mounts.txt"
df -B1 /root /home
ps3cli /c1 /v0 del help || true
ps3cli /c1 add vd help
ps3cli /c1 show cacheflushint
ps3cli /c1 show preservedcache
ps3cli /c1 /bbu show status
