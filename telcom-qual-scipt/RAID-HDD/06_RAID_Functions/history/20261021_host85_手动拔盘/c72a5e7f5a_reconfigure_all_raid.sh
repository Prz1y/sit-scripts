#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021
exec > >(tee "$base/reconfigure_all_raid_20261021.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
if fuser /dev/sdb /dev/sdc 2>/dev/null; then exit 44; fi
[[ -z $(lsblk -nr -o MOUNTPOINTS /dev/sdb /dev/sdc | tr -d '[:space:]') ]]
ps3cli /c1 /v0 show all
ps3cli /c3 /v0 show all
ps3cli /c3 /v1 show all
ps3cli /c1 /e0 /sall show rebuild
ps3cli /c3 /e0 /sall show rebuild
printf '\n=== DELETE EXISTING VDS ===\n'
ps3cli /c1 /v0 del
ps3cli /c3 /v0 del
ps3cli /c3 /v1 del
printf '\n=== VERIFY ALL VDS CLEARED ===\n'
ps3cli /call show all
if ps3cli /c1 /vall show all | grep -E '\|[0-9]+/[0-9]+[[:space:]]*\|RAID'; then exit 45; fi
if ps3cli /c3 /vall show all | grep -E '\|[0-9]+/[0-9]+[[:space:]]*\|RAID'; then exit 46; fi
printf '\n=== SET JBOD SLOT 0:2 ===\n'
ps3cli /c1 /e0 /s2 set jbod
printf '\n=== CREATE TWO-DISK RAID1 ON 0:0-1 ===\n'
ps3cli /c1 add vd r1 drives=0:0-1 size=all name=HOST85_R1 pdcache=off WT nora strip=64 SectorSize=512
printf '\n=== CREATE SINGLE-DISK RAID0 ON 0:3 (PD STATE ONLINE) ===\n'
ps3cli /c1 add vd r0 drives=0:3 size=all name=HOST85_ONLINE pdcache=off WT nora strip=64 SectorSize=512
printf '\n=== FINAL VERIFICATION ===\n'
ps3cli /c1 /vall show all
ps3cli /c1 /e0 /sall show
ps3cli /c1 /e0 /sall show rebuild
ps3cli /c3 /vall show all
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
date -Is
