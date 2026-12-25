#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
base=/root/raid10i_manualpull_20261021
ps3cli /c1 /e0 /s0 show all | grep -F PPH9YBXP
ps3cli /c1 /e0 /s1 show all | grep -F PPHA8U6P
ps3cli /c1 /e0 /s2 show all | grep -F PPHA391P
ps3cli /c1 /v0 show all | tee "$base/target_v0.txt"
grep -F 2250000155e26db5 "$base/target_v0.txt"
grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Optl' "$base/target_v0.txt"
device=$(sed -n 's/.*OS Drive Name[[:space:]]*=[[:space:]]*//p' "$base/target_v0.txt")
[[ -z $(lsblk -nr -o MOUNTPOINTS "$device" | tr -d '[:space:]') ]]
if fuser "$device" 2>/dev/null; then exit 44; fi
ps3cli /c1 /e0 /s2 delete hotsparedrive
ps3cli /c1 /e0 /s2 set jbod
ps3cli /c1 /e0 /s2 show
ps3cli /c1 /e0 /s0 start locate
ps3cli /c1 set rebuildrate help
date -Is
