#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021/raid5
exec > >(tee "$base/create_terminal.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
ps3cli /c1 /v1 show all > "$base/predelete_v1.txt"
grep -F 2260000155431732 "$base/predelete_v1.txt"
[[ -z $(lsblk -nr -o MOUNTPOINTS /dev/sdc | tr -d '[:space:]') ]]
if fuser /dev/sdc 2>/dev/null; then exit 44; fi
sha256sum -c "$base/image.sha256"
[[ $(sha256sum /dev/sdc | cut -d' ' -f1) == $(cut -d' ' -f1 "$base/image.sha256") ]]
ps3cli /c1 /e0 /s3 show all | grep -F PPH9YENP
ps3cli /c1 /e0 /s4 show all | grep -F PPHA38WP
ps3cli /c1 /e0 /s5 show all | grep -F PPH9X8MP
ps3cli /c1 /e0 /s6 show all | grep -F PPHA912P
ps3cli /c1 /e0 /s7 show all | grep -F PPH6376P
ps3cli /c1 /v1 del
ps3cli /c1 add vd r5 drives=0:3-7 size=1GB name=CASE10_R5_PULL pdcache=off WT nora strip=64 SectorSize=512
ps3cli /c1 /v1 set autobgi=off
ps3cli /c1 /v1 show all | tee "$base/raid5_created.txt"
grep -E '\|1/1[[:space:]]*\|RAID5' "$base/raid5_created.txt"
ps3cli /c1 /v1 start init full
ps3cli /c1 /v1 show init
date -Is
