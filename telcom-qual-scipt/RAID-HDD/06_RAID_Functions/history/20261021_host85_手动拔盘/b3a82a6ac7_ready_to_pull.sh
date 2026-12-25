#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
base=/root/raid10i_manualpull_20261021
mkdir -p "$base/s0"
ps3cli /c1 /e0 /s0 show all | grep -F PPH9YBXP
ps3cli /c1 /e0 /s2 show | tee "$base/s0/spare_disabled.txt"
grep -E '\|0:2[[:space:]]*\|[0-9]+[[:space:]]*\|JBOD' "$base/s0/spare_disabled.txt"
ps3cli /c1 /v0 show all | tee "$base/s0/before_v0.txt"
grep -F 2250000155e26db5 "$base/s0/before_v0.txt"
grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Optl' "$base/s0/before_v0.txt"
device=$(sed -n 's/.*OS Drive Name[[:space:]]*=[[:space:]]*//p' "$base/s0/before_v0.txt")
[[ -z $(lsblk -nr -o MOUNTPOINTS "$device" | tr -d '[:space:]') ]]
if fuser "$device" 2>/dev/null; then exit 44; fi
ps3cli /c1 /e0 /s0 abort locate
ps3cli /c1 set rebuildrate=1
ps3cli /c1 show rebuildrate
ipmitool sel elist > "$base/s0/sel_before.txt"
ps3cli /c1 show events type=latest count=15 > "$base/s0/events_before.txt"
date -Is | tee "$base/s0/pull_ready_at.txt"
echo READY_FOR_MANUAL_PULL_S0_PPH9YBXP
