#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/disk_fw_vendor954_20261013_1525
mkdir "$base"
exec > >(tee "$base/preparation.txt") 2>&1
trap 'rc=$?; printf "EXIT_CODE=%s\n" "$rc"' EXIT
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
for name in fio ps3cli stressapptest memtester badblocks; do if pgrep -x "$name" >/dev/null; then echo "STOP: active $name"; exit 5; fi; done
ps3cli /c1 show all > "$base/controller_original.txt"
ps3cli /c1 /v1 show all > "$base/raid1_original.txt"
ps3cli /c1 /e65 /s6 show all > "$base/disk_original.txt"
ps3cli /c1 /e65 /s6 show smart > "$base/smart_original.txt"
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$base/lsblk_original.txt"
ipmitool sel elist > "$base/sel_original.txt"
grep -q 'SN *= *66JP6XEL' "$base/disk_original.txt"
grep -q 'Firmware Revision *= *LVGAWHA2' "$base/disk_original.txt"
grep -Eq '\|65:6 *\|25 *\|Online *\|1 *\|' "$base/raid1_original.txt"
grep -Eq '\|65:7 *\|26 *\|Online *\|1 *\|' "$base/raid1_original.txt"
if findmnt -rn -S /dev/sdc | grep -q .; then echo 'STOP: RAID1 mounted'; exit 6; fi
printf 'AUTHORIZED_COMMAND=ps3cli /c1 /v1 del force\n'
ps3cli /c1 /v1 del force | tee "$base/delete_raid1.txt"
grep -Eq 'Status *= *Success' "$base/delete_raid1.txt"
printf 'AUTHORIZED_COMMAND=ps3cli /c1 /e65 /s6 set jbod\n'
ps3cli /c1 /e65 /s6 set jbod | tee "$base/set_jbod.txt"
grep -Eq 'Status *= *Success' "$base/set_jbod.txt"
sleep 5
ps3cli /c1 /e65 /s6 show jbod all | tee "$base/jbod_target.txt"
ps3cli /c1 show all > "$base/controller_jbod.txt"
lsblk -dn -o NAME,SERIAL,MODEL > "$base/lsblk_serials.txt"
cat "$base/lsblk_serials.txt"
smartctl --scan-open

printf '\nATA_IDENTIFY\n'
hdparm -I /dev/sdc
