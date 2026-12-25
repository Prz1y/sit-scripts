#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ppgawd07_retry_once_20261013
mkdir "$base"
exec > >(tee "$base/execution.txt") 2>&1
trap 'rc=$?; printf "EXIT_CODE=%s\n" "$rc"; date -Is > "$base/end.txt"' EXIT
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
for name in fio ps3cli hdparm stressapptest memtester badblocks; do if pgrep -x "$name" >/dev/null;then echo "STOP: active $name";exit 3;fi;done
date -Is > "$base/start.txt"
ps3cli /c1 /e65 /s6 show all > "$base/disk_before.txt"
ps3cli /c1 /e65 /s6 show smart > "$base/smart_before.txt"
ps3cli /c1 show all > "$base/controller_before.txt"
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$base/lsblk_before.txt"
dmesg --time-format iso > "$base/dmesg_before.txt"
cp -p /var/log/messages "$base/messages_before.txt"
ipmitool sel elist > "$base/sel_before.txt"
grep -q 'SN *= *66JP6XEL' "$base/disk_before.txt"
grep -q 'Firmware Revision *= *LVGAWHA2' "$base/disk_before.txt"
for op in bgi init cc; do
 ps3cli /c1 /vall show "$op" > "$base/${op}_before.txt"
 if grep -E '^ *\|[0-9]' "$base/${op}_before.txt" | grep -v 'Not in Progress' | grep -q .;then echo 'STOP: active VD operation';exit 4;fi
done
image=/root/disk_fw_hdparm954_20261013_1527/PPGAWD07.fst
printf 'b25df7e144d9c29d272e372d5e53b333d68f48f750754a03419e1a5c1c856b7d  %s\n' "$image" | sha256sum -c - > "$base/image_hash.txt"
printf 'PPGAWD07_RETRY_COMMAND=ps3cli /c1 /e65 /s6 download src=%s mode=7\n' "$image"
set +e
ps3cli /c1 /e65 /s6 download "src=$image" mode=7 2>&1 | tee "$base/download.txt"
rc=${PIPESTATUS[0]}
set -e
printf '%s\n' "$rc" > "$base/download_exit.txt"
sleep 30
for attempt in 1 2 3; do
 if ps3cli /c1 /e65 /s6 show all > "$base/disk_after_attempt$attempt.txt";then cp "$base/disk_after_attempt$attempt.txt" "$base/disk_after.txt";break;fi
 sleep 10
done
ps3cli /c1 /e65 /s6 show smart > "$base/smart_after.txt"
ps3cli /c1 show all > "$base/controller_after.txt"
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$base/lsblk_after.txt"
dmesg --time-format iso > "$base/dmesg_after.txt"
cp -p /var/log/messages "$base/messages_after.txt"
ipmitool sel elist > "$base/sel_after.txt"
[[ $rc == 0 ]] && grep -Eq 'Status *= *Success' "$base/download.txt" || { echo 'PPGAWD07_RETRY=FAIL';exit 5; }
grep -q 'Firmware Revision *= *PPGAWD07' "$base/disk_after.txt"
echo 'PPGAWD07_RETRY=PASS'
