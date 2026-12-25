#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
base=/root/raid10i_manualpull_20261021/raid5
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
ps3cli /c1 /e0 /s3 show all | grep -F PPH9YENP
ps3cli /c1 /e0 /s3 abort locate
ps3cli /c1 /v1 show | tee "$base/before_pull_v1.txt"
grep -E '\|1/1[[:space:]]*\|RAID5[[:space:]]*\|Optl' "$base/before_pull_v1.txt"
ipmitool sel elist > "$base/sel_before_pull.txt"
ps3cli /c1 show events type=latest count=15 > "$base/events_before_pull.txt"
date -Is | tee "$base/pull_ready_at.txt"
