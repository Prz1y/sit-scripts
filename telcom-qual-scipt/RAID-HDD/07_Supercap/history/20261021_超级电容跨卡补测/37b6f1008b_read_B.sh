#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021/read_B
data=/home/raid10i_supercap_cross_20261021/cardB
mkdir -p "$base"
exec > >(tee "$base/read.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
[[ ! -e "$data/out_2" ]]
ps3cli /c1 /v2 show all | tee "$base/target.txt"
grep -F SC13_POWERLOSS "$base/target.txt"
grep -F 22a5000155f71d1a "$base/target.txt"
ps3cli /c1 /e0 /s2 show all | grep -F 69HV71RF
device=$(sed -n 's/.*OS Drive Name[[:space:]]*=[[:space:]]*//p' "$base/target.txt")
[[ -b "$device" ]]
[[ $(lsblk -dn -o WWN "$device" | tr -d '[:space:]') == 0x22a5000155f71d1a ]]
udevadm info --query=property --name="$device" | grep -F 'ID_PATH=pci-0000:41:00.1-'
[[ -z $(lsblk -nr -o MOUNTPOINTS "$device" | tr -d '[:space:]') ]]
dd if="$device" of="$data/out_2" bs=1M count=16384 iflag=direct oflag=direct conv=excl status=progress
[[ $(stat -c %s "$data/out_2") == 17179869184 ]]
md5sum "$data/out_2" | tee "$base/out_2.md5"
date -Is
echo CARD_B_READ_COMPLETE
