#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021
exec > >(tee "$base/configure_10i_all8_raid5_20261021.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
printf '\n=== PRECHECK 10I ===\n'
ps3cli /c1 show all
ps3cli /c1 /e0 /sall show
ps3cli /c1 /vall show all
ps3cli /c1 /e0 /sall show rebuild
printf '\n=== CURRENT BLOCK DEVICE USE ===\n'
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
if findmnt -rn -S /dev/sdb -S /dev/sdc -S /dev/sdd | grep -q .; then exit 44; fi
if fuser /dev/sdb /dev/sdc /dev/sdd 2>/dev/null; then exit 45; fi
for slot in {0..7}; do
  ps3cli /c1 /e0 /s${slot} show | grep -F 'WUH722020CLE604'
done
printf '\n=== REMOVE 10I TEST LAYOUT ===\n'
ps3cli /c1 /v0 del
ps3cli /c1 /v1 del
ps3cli /c1 show all
printf '\n=== RETURN JBOD DRIVE TO RAID ELIGIBLE STATE ===\n'
ps3cli /c1 /e0 /s2 set good force
ps3cli /c1 /e0 /sall show
printf '\n=== CREATE RAID5 USING ALL EIGHT 10I DRIVES ===\n'
ps3cli /c1 add vd r5 drives=0:0-7 size=all name=HOST85_R5_PULL pdcache=off WT nora strip=64 SectorSize=512
printf '\n=== FINAL 10I READBACK ===\n'
ps3cli /c1 show all
ps3cli /c1 /v0 show all
ps3cli /c1 /v0 show init
ps3cli /c1 /e0 /sall show
ps3cli /c1 /e0 /sall show rebuild
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
date -Is
