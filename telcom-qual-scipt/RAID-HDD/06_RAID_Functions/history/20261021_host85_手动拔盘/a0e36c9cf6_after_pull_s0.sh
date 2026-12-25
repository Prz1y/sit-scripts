#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
for ((i=0;i<30;i++)); do
  ps3cli /c1 /e0 /sall show > "$base/s0/after_pull_drives.txt"
  if ! grep -Eq '\|0:0[[:space:]]*\|' "$base/s0/after_pull_drives.txt"; then break; fi
  sleep 2
done
set -x
date -Is
cat "$base/s0/after_pull_drives.txt"
if grep -E '\|0:0[[:space:]]*\|' "$base/s0/after_pull_drives.txt"; then echo TARGET_STILL_PRESENT; exit 44; fi
ps3cli /c1 /v0 show all | tee "$base/s0/after_pull_v0.txt"
grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Dgrd' "$base/s0/after_pull_v0.txt"
ps3cli /c1 /e0 /s1 show all | grep -F PPHA8U6P
ps3cli /c1 /vall show
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
ps3cli /c1 show events type=latest count=25 > "$base/s0/events_after_pull.txt"
ipmitool sel elist > "$base/s0/sel_after_pull.txt"
cat "$base/s0/events_after_pull.txt"
cat "$base/s0/sel_after_pull.txt"
date -Is
echo TARGET_S0_MISSING_AND_RAID1_DEGRADED
