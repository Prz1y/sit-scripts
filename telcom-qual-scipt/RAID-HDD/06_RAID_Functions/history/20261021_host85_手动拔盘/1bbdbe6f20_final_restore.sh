#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
base=/root/raid10i_manualpull_20261021
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
mkdir -p "$base/final"
ps3cli /c1 /e0 /s0 show all | tee "$base/final/s0.txt"
grep -F PPH9YBXP "$base/final/s0.txt"
ps3cli /c1 /v0 show | tee "$base/final/v0.txt"
grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Optl' "$base/final/v0.txt"
ps3cli /c1 set rebuildrate=30
ps3cli /c1 /e0 /s2 show all | tee "$base/final/s2_before.txt"
grep -F PPHA391P "$base/final/s2_before.txt"
grep -E '\|0:2[[:space:]]*\|22[[:space:]]*\|JBOD' "$base/final/s2_before.txt"
ps3cli /c1 /e0 /s2 set good force
ps3cli /c1 /e0 /s2 add hotsparedrive
ps3cli /c1 /e0 /sall show | tee "$base/final/drives.txt"
grep -E '\|0:2[[:space:]]*\|22[[:space:]]*\|GHS' "$base/final/drives.txt"
ps3cli /c1 /vall show all > "$base/final/volumes.txt"
ps3cli /c3 /vall show all > "$base/final/volumes_18i.txt"
ps3cli /c1 /e0 /sall show rebuild > "$base/final/rebuild.txt"
ps3cli /c1 show all > "$base/final/controller.txt"
ps3cli /c1 show events type=latest count=60 > "$base/final/events.txt"
ipmitool sel elist > "$base/final/sel.txt"
filter(){ grep -E 'SCSI NAA ID|Number of Blocks|Strip Size|Sector Size|^ *\|[0-9]+/[0-9]+|^ *\|0:[0-9]+ ' "$1"; }
filter "$base/baseline/volumes.txt" > "$base/final/reference.txt"
filter "$base/final/volumes.txt" > "$base/final/current.txt"
diff -u "$base/final/reference.txt" "$base/final/current.txt"
filter "$base/baseline/volumes_18i.txt" > "$base/final/reference18i.txt"
filter "$base/final/volumes_18i.txt" > "$base/final/current18i.txt"
diff -u "$base/final/reference18i.txt" "$base/final/current18i.txt"
echo FINAL_RESTORATION_VERIFIED
date -Is
