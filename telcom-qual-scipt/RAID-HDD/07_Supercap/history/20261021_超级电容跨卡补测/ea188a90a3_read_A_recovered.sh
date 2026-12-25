#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021
data=/home/raid10i_supercap_cross_20261021/cardA
mkdir -p "$base/recovery"
exec > >(tee "$base/recovery/read_verify.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
[[ $(cat /proc/sys/kernel/random/boot_id) != $(cat "$base/power/boot_id_before.txt") ]]
if pgrep -x fio; then exit 42; fi
[[ ! -e "$data/out_1" ]]
ps3cli /c1 /v0 show all | tee "$base/recovery/target.txt"
grep -F 22a5000155f71d1a "$base/recovery/target.txt"
grep -F SC13_POWERLOSS "$base/recovery/target.txt"
device=$(sed -n 's/.*OS Drive Name[[:space:]]*=[[:space:]]*//p' "$base/recovery/target.txt")
[[ -b "$device" ]]
[[ $(lsblk -dn -o WWN "$device" | tr -d '[:space:]') == 0x22a5000155f71d1a ]]
udevadm info --query=property --name="$device" | grep -F 'ID_PATH=pci-0000:41:00.1-'
[[ -z $(lsblk -nr -o MOUNTPOINTS "$device" | tr -d '[:space:]') ]]
dd if="$device" of="$data/out_1" bs=1M count=16384 iflag=direct oflag=direct conv=excl status=progress
[[ $(stat -c %s "$data/out_1") == 17179869184 ]]
md5sum "$data/in_1" "$data/out_1" | tee "$base/recovery/md5.txt"
input_md5=$(awk 'NR==1 {print $1}' "$base/recovery/md5.txt")
output_md5=$(awk 'NR==2 {print $1}' "$base/recovery/md5.txt")
[[ "$input_md5" == 8b4ca4e856e34d537cc31b600392bc3e ]]
[[ "$input_md5" == "$output_md5" ]]
echo CARD_A_POWER_RECOVERY_MD5_MATCH
ps3cli /c1 show preservedcache
ps3cli /c1 /bbu show status
date -Is
