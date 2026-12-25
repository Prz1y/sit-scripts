#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021
source=/home/raid10i_supercap_cross_20261021/cardA/in_1
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then echo STOP_FIO_RUNNING; exit 42; fi
[[ $(stat -c %s "$source") == 17179869184 ]]
[[ $(cat "$base/input/process_exit.txt") == 0 ]]
expected=$(awk '{print $1}' "$base/input/input.md5")
[[ "$expected" =~ ^[0-9a-f]{32}$ ]]
[[ "$expected" != 14364df1725379759511fd7dc9dac6c8 ]]
cat "$base/input/input.md5"
mkdir -p "$base/write"
[[ ! -e "$base/write/dd_exit.txt" ]]
exec > >(tee "$base/write/dd.txt") 2>&1
set -x
ps3cli /c1 /v0 show all | tee "$base/write/target_before.txt"
grep -F '22a5000155f71d1a' "$base/write/target_before.txt"
grep -F 'SC13_POWERLOSS' "$base/write/target_before.txt"
grep -F 'NR|WB' "$base/write/target_before.txt"
grep -F 'Disk Cache Policy             = Disabled' "$base/write/target_before.txt"
device=$(sed -n 's/.*OS Drive Name[[:space:]]*=[[:space:]]*//p' "$base/write/target_before.txt")
[[ -b "$device" ]]
[[ $(lsblk -dn -o WWN "$device" | tr -d '[:space:]') == 0x22a5000155f71d1a ]]
udevadm info --query=property --name="$device" | grep -F 'ID_PATH=pci-0000:41:00.1-'
[[ -z $(lsblk -nr -o MOUNTPOINTS "$device" | tr -d '[:space:]') ]]
if fuser "$device" 2>/dev/null; then echo STOP_DEVICE_IN_USE; exit 43; fi
ps3cli /c1 /v0 show autobgi | tee "$base/write/autobgi_before.txt"
grep -E '\|0[[:space:]]*\|Off[[:space:]]*\|' "$base/write/autobgi_before.txt"
ps3cli /c1 /bbu show status | tee "$base/write/bbu_before.txt"
grep -E '\|State[[:space:]]*\|Optimal[[:space:]]*\|' "$base/write/bbu_before.txt"
ps3cli /c1 set cacheflushint=50
ps3cli /c1 show cacheflushint
date -Is | tee "$base/write/start_at.txt"
rc=0
dd if="$source" of="$device" bs=1M count=16384 iflag=direct oflag=direct status=progress || rc=$?
printf '%s\n' "$rc" > "$base/write/dd_exit.txt"
date -Is | tee "$base/write/completed_at.txt"
if [[ "$rc" == 0 ]]; then
  printf '\nDD_COMPLETE_PULL_BOTH_MEMBERS_NOW: 65:4=69HV71RF 65:5=66JP3XUL\n'
else
  echo DD_FAILED_DO_NOT_PULL
fi
exit "$rc"
