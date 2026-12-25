#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021/disk_fw_same_20261022
[[ -d "$base" ]]
[[ $(cat "$base/exit.txt") == 1 ]]
mv "$base/exit.txt" "$base/initial_capture_exit.txt"
mv "$base/upgrade01/after" "$base/upgrade01/after_initial_capture"
exec > >(tee "$base/execution.txt") 2>&1
trap 'rc=$?; echo "$rc" > "$base/exit.txt"; date -Is > "$base/end.txt"' EXIT
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
for n in fio dd hdparm ps3cli badblocks;do ! pgrep -x "$n" >/dev/null || exit 3;done
[[ $(udevadm info --query=path --name=/dev/sda) == */ata* ]]
ps3cli /call show all > "$base/controller_gate.txt"
[[ $(grep -c 'Virtual Drives Count  = 0' "$base/controller_gate.txt") == 2 ]]
[[ $(grep -cE '^ *\|65:[0-9]+ .*\|UGood ' "$base/controller_gate.txt") == 12 ]]
image=/root/disk_fw_hdparm954_20261013_1527/LVGAWHA2.fst
printf 'c323af3784129a7ddf01616ac4003b967895cf627e2d06d647f782ac8478b560  %s\n' "$image" | sha256sum -c - > "$base/image_hash.txt"
snapshot() {
 local d=$1;mkdir "$d"
 date -Is > "$d/time.txt"
 ps3cli /c1 /e65 /s6 show all > "$d/disk.txt"
 ps3cli /c1 /e65 /s6 show smart > "$d/smart.txt"
 for attempt in 1 2 3 4 5 6;do
  if ps3cli /call show all > "$d/controllers_attempt$attempt.txt";then cp "$d/controllers_attempt$attempt.txt" "$d/controllers.txt";break;fi
  sleep 10
 done
 [[ -s "$d/controllers.txt" ]]
 lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT > "$d/lsblk.txt"
 findmnt -rn -o SOURCE,TARGET > "$d/mounts.txt"
 dmesg --time-format iso > "$d/dmesg.txt"
 cp -p /var/log/messages "$d/messages.txt"
 ipmitool sel elist > "$d/sel.txt"
 cat /proc/sys/kernel/random/boot_id > "$d/boot_id.txt"
 grep -q 'SN *= *66JP6XEL' "$d/disk.txt"
 grep -q 'Firmware Revision *= *LVGAWHA2' "$d/disk.txt"
 grep -Eq '\|65:6 *\|25 *\|UGood' "$d/disk.txt"
}
snapshot "$base/upgrade01/after"
date -Is > "$base/upgrade01/end.txt"
echo "ROUND=upgrade01 FLASH_AND_READBACK=PASS"
for label in upgrade02 upgrade03 downgrade01 downgrade02 downgrade03;do
 out=$base/$label;mkdir "$out"
 snapshot "$out/before"
 date -Is > "$out/start.txt"
 echo "ROUND=$label TARGET=/c1/e65/s6 SN=66JP6XEL FW=LVGAWHA2"
 echo "COMMAND=ps3cli /c1 /e65 /s6 download src=$image mode=7" > "$out/command.txt"
 set +e
 timeout 180 ps3cli /c1 /e65 /s6 download "src=$image" mode=7 > "$out/download.txt" 2>&1
 rc=$?
 set -e
 echo "$rc" > "$out/download_exit.txt"
 cat "$out/download.txt"
 [[ $rc == 0 ]] && grep -Eq 'Status *= *Success' "$out/download.txt"
 sleep 30
 snapshot "$out/after"
 date -Is > "$out/end.txt"
 echo "ROUND=$label FLASH_AND_READBACK=PASS"
done
echo SIX_ROUNDS_COMPLETE
