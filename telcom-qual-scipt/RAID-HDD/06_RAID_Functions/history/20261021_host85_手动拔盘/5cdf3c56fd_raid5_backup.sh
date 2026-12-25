#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021/raid5
mkdir -p "$base"
exec > >(tee "$base/preparation_terminal.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
ps3cli /c1 /v1 show all > "$base/original_v1.txt"
grep -F 2260000155431732 "$base/original_v1.txt"
grep -E '\|1/1[[:space:]]*\|RAID0[[:space:]]*\|Optl' "$base/original_v1.txt"
dev=$(sed -n 's/.*OS Drive Name[[:space:]]*=[[:space:]]*//p' "$base/original_v1.txt")
[[ "$dev" == /dev/sdc ]]
[[ -z $(lsblk -nr -o MOUNTPOINTS "$dev" | tr -d '[:space:]') ]]
if fuser "$dev" 2>/dev/null; then exit 44; fi
size=$(blockdev --getsize64 "$dev")
[[ "$size" == 1073479680 ]]
avail=$(df -B1 --output=avail "$base" | tail -1)
(( avail > size + 1073741824 ))
ps3cli /c1 /vall show all > "$base/original_volumes.txt"
ps3cli /c1 /e0 /sall show all > "$base/original_drives.txt"
[[ ! -e "$base/original_v1.img" ]]
dd if="$dev" of="$base/original_v1.img" bs=4M iflag=direct status=progress
sync
[[ $(stat -c %s "$base/original_v1.img") == "$size" ]]
sha256sum "$base/original_v1.img" | tee "$base/image.sha256"
sha256sum "$dev" | tee "$base/device.sha256"
[[ $(cut -d' ' -f1 "$base/image.sha256") == $(cut -d' ' -f1 "$base/device.sha256") ]]
echo ORIGINAL_RAID0_BACKUP_VERIFIED
date -Is
