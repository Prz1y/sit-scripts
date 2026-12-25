#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ppgawd07_retry_once_20261013
ps3cli /c1 /e65 /s6 show all > "$base/disk_verified.txt"
ps3cli /c1 /e65 /s6 show smart > "$base/smart_verified.txt"
ps3cli /c1 show all > "$base/controller_verified.txt"
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$base/lsblk_verified.txt"
dmesg --time-format iso > "$base/dmesg_verified.txt"
cp -p /var/log/messages "$base/messages_verified.txt"
ipmitool sel elist > "$base/sel_verified.txt"
ipmitool mc info > "$base/bmc_verified.txt"
date -Is > "$base/verified_time.txt"
grep -q 'Firmware Revision *= *LVGAWHA2' "$base/disk_verified.txt"
grep -q 'SN *= *66JP6XEL' "$base/disk_verified.txt"
grep -Eq '\|65:6 *\|25 *\|Online *\|1 *\|' "$base/disk_verified.txt"
grep -q 'Controller Status *= *Optimal' "$base/controller_verified.txt"
[[ $(cat "$base/download_exit.txt") != 0 ]]
grep -q 'SCSI command failed' "$base/download.txt"
printf 'PPGAWD07_RETRY=FAIL\nPOST_STATE=PASS\nFW_BEFORE=LVGAWHA2\nFW_AFTER=LVGAWHA2\n'
