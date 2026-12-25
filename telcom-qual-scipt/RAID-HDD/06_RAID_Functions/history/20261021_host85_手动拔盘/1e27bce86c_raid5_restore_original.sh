#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021/raid5
exec > >(tee "$base/restore_terminal.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
sha256sum -c "$base/image.sha256"
ps3cli /c1 /v1 show all > "$base/prerestore_v1.txt"
grep -F 225d000155366a59 "$base/prerestore_v1.txt"
grep -E '\|1/1[[:space:]]*\|RAID5[[:space:]]*\|Optl' "$base/prerestore_v1.txt"
dev=$(sed -n 's/.*OS Drive Name[[:space:]]*=[[:space:]]*//p' "$base/prerestore_v1.txt")
[[ -z $(lsblk -nr -o MOUNTPOINTS "$dev" | tr -d '[:space:]') ]]
if fuser "$dev" 2>/dev/null; then exit 44; fi
ps3cli /c1 /v1 del
ps3cli /c1 add vd r0 drives=0:3-7 size=1GB name=I10_RESERVED pdcache=off WT nora strip=64 SectorSize=512
ps3cli /c1 /v1 show all | tee "$base/restored_v1.txt"
grep -E '\|1/1[[:space:]]*\|RAID0[[:space:]]*\|Optl' "$base/restored_v1.txt"
udevadm settle
dev=$(sed -n 's/.*OS Drive Name[[:space:]]*=[[:space:]]*//p' "$base/restored_v1.txt")
[[ "$dev" == /dev/sd* ]]
[[ -z $(lsblk -nr -o MOUNTPOINTS "$dev" | tr -d '[:space:]') ]]
[[ $(blockdev --getsize64 "$dev") == $(stat -c %s "$base/original_v1.img") ]]
dd if="$base/original_v1.img" of="$dev" bs=4M oflag=direct conv=fsync status=progress
sha256sum "$dev" | tee "$base/restored_device.sha256"
[[ $(cut -d' ' -f1 "$base/restored_device.sha256") == $(cut -d' ' -f1 "$base/image.sha256") ]]
ps3cli /c1 /e0 /s2 show all | grep -F PPHA391P
ps3cli /c1 /e0 /s2 set good force
ps3cli /c1 /e0 /s2 add hotsparedrive
ps3cli /c1 /e0 /sall show | tee "$base/final_drives.txt"
ps3cli /c1 /vall show all > "$base/final_volumes.txt"
ps3cli /c3 /vall show all > "$base/final_18i.txt"
ps3cli /c1 /e0 /sall show rebuild > "$base/final_rebuild.txt"
ps3cli /c1 show all > "$base/final_controller.txt"
ipmitool sel elist > "$base/final_sel.txt"
echo ORIGINAL_RAID0_DATA_RESTORED_AND_VERIFIED
date -Is
