#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021/final
mkdir -p "$base"
set -x
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
date -Is
ps3cli /c1 /e0 /s2 show all | grep -F PPHA391P
ps3cli /c1 /e0 /s2 show | tee "$base/hotspare.txt"
grep -E '\|0:2[[:space:]]*\|[0-9]+[[:space:]]*\|GHS' "$base/hotspare.txt"
ps3cli /c1 /vall show
ps3cli /c3 /vall show
ps3cli /c1 /e0 /sall show
ps3cli /c1 show preservedcache
for op in init bgi cc; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 /e0 /sall show rebuild
ps3cli /c1 show patrolread
ps3cli /call show all > "$base/controllers.txt"
ps3cli /c1 /vall show all > "$base/volumes.txt"
ps3cli /c3 /vall show all > "$base/volumes_18i.txt"
ps3cli /c1 /e0 /sall show all > "$base/drives.txt"
ps3cli /c1 show events type=latest count=100 > "$base/events_latest100.txt"
ipmitool sel elist > "$base/sel.txt"
pgrep -ax fio || true
pgrep -ax dd || true
date -Is
echo CARD_B_SITE_RESTORED
