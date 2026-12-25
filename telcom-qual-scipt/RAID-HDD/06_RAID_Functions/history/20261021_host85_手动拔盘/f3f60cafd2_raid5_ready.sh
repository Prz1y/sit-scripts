#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021/raid5
exec > >(tee "$base/ready_terminal.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /v1 show init | tee "$base/init_finished.txt"
! grep -Fq '|In Progress' "$base/init_finished.txt"
ps3cli /c1 /v1 show all | tee "$base/ready_v1.txt"
grep -F 225d000155366a59 "$base/ready_v1.txt"
grep -E '\|1/1[[:space:]]*\|RAID5[[:space:]]*\|Optl' "$base/ready_v1.txt"
ps3cli /c1 /e0 /s3 show all | tee "$base/target.txt"
grep -F PPH9YENP "$base/target.txt"
ps3cli /c1 /e0 /s2 show all | grep -F PPHA391P
ps3cli /c1 /e0 /s2 delete hotsparedrive
ps3cli /c1 /e0 /s2 set jbod
ps3cli /c1 /e0 /s3 start locate
ps3cli /c1 /e0 /sall show
ipmitool sel elist > "$base/sel_ready.txt"
echo RAID5_READY_TARGET_LOCATE_ON
date -Is
