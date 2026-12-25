#!/bin/bash
set -u
export LC_ALL=C
date -Is
echo MOUNTS
findmnt -rn -o SOURCE,TARGET
echo SWAP
swapon --show
echo BLOCK_DEVICES
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
echo CANDIDATE_DISKS
ps3cli /c1 /e65 /s4 show all
ps3cli /c1 /e65 /s5 show all
echo CANDIDATE_VOLUMES
ps3cli /c1 /v0 show all
ps3cli /c1 /v1 show all
echo BLOCK_HOLDERS
for n in /sys/class/block/sd*/holders; do printf '%s ' "$n"; ls "$n"; done
echo OPEN_DISK_HANDLES
if command -v lsof >/dev/null; then lsof /dev/sd[b-m] 2>/dev/null || true; else fuser -v /dev/sd[b-m] 2>&1 || true; fi
echo IO_COUNTERS_FIRST
cat /proc/diskstats
sleep 3
echo IO_COUNTERS_SECOND
cat /proc/diskstats
