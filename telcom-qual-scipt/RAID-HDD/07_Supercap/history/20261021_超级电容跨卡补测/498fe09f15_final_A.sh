#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021/final
mkdir -p "$base"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
for ((i=0;i<30;i++)); do
  date -Is
  ps3cli /c1 /e65 /s4 show rebuild
  ps3cli /c1 /v0 show | tee "$base/v0_status.txt"
  if grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Optl' "$base/v0_status.txt"; then break; fi
  sleep 5
done
grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Optl' "$base/v0_status.txt"
set -x
ps3cli /c1 /e65 /s4 abort locate
ps3cli /c1 /e65 /s5 abort locate
ps3cli /c1 show cacheflushint
ps3cli /c1 /v0 show autobgi
ps3cli /c1 show preservedcache
ps3cli /c1 /e65 /sall show
ps3cli /c1 /vall show
for op in init bgi cc; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 /e65 /s4 show rebuild
ps3cli /c1 show patrolread
ps3cli /c1 /vall show all > "$base/volumes.txt"
ps3cli /c1 /e65 /sall show all > "$base/drives.txt"
ps3cli /call show all > "$base/controllers.txt"
ps3cli /c1 show events type=latest count=100 > "$base/events_latest100.txt"
ipmitool sel elist > "$base/sel.txt"
cat /root/raid10i_supercap_cross_20261021/recovery/md5.txt
cat /root/raid10i_supercap_cross_20261021/recovery/process_exit.txt
pgrep -ax fio || true
pgrep -ax dd || true
date -Is
echo CARD_A_SITE_RESTORED
