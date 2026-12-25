#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021/raid5
exec > >(tee "$base/after_pull_terminal.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
ps3cli /c1 /e0 /sall show | tee "$base/after_pull_drives.txt"
! grep -E '^ *\|0:3[[:space:]]*\|' "$base/after_pull_drives.txt"
ps3cli /c1 /v1 show | tee "$base/after_pull_v1.txt"
grep -E '\|1/1[[:space:]]*\|RAID5[[:space:]]*\|Dgrd' "$base/after_pull_v1.txt"
ps3cli /c1 /v0 show
ps3cli /c1 show events type=latest count=20 > "$base/events_after_pull.txt"
ipmitool sel elist > "$base/sel_after_pull.txt"
diff -u "$base/sel_before_pull.txt" "$base/sel_after_pull.txt" || true
cat "$base/events_after_pull.txt"
date -Is
