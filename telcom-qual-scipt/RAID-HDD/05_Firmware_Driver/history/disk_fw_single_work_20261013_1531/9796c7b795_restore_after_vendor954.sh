#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/disk_fw_vendor954_20261013_1525
exec > >(tee "$base/restoration.txt") 2>&1
trap 'rc=$?; printf "EXIT_CODE=%s\n" "$rc"' EXIT
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
for name in fio ps3cli stressapptest memtester badblocks; do if pgrep -x "$name" >/dev/null; then exit 5; fi; done
ps3cli /c1 /e65 /s6 show all > "$base/disk_before_restore.txt"
grep -q 'SN *= *66JP6XEL' "$base/disk_before_restore.txt"
grep -q 'Firmware Revision *= *LVGAWHA2' "$base/disk_before_restore.txt"
smartctl -x -j -d sat /dev/sdc > "$base/smartctl_final_jbod.json"
smartctl -x -d sat /dev/sdc > "$base/smartctl_final_jbod.txt"
if findmnt -rn -S /dev/sdc | grep -q .; then echo 'STOP: JBOD mounted'; exit 6; fi
printf 'AUTHORIZED_COMMAND=ps3cli /c1 /e65 /s6 set good force\n'
ps3cli /c1 /e65 /s6 set good force | tee "$base/set_good.txt"
grep -Eq 'Status *= *Success' "$base/set_good.txt"
printf 'AUTHORIZED_COMMAND=ps3cli /c1 add vd r1 drives=65:6-7 size=22351GB name=RAID1 pdcache=off WT nora strip=64 SectorSize=512\n'
ps3cli /c1 add vd r1 drives=65:6-7 size=22351GB name=RAID1 pdcache=off WT nora strip=64 SectorSize=512 | tee "$base/recreate_raid1.txt"
grep -Eq 'Status *= *Success' "$base/recreate_raid1.txt"
sleep 5
ps3cli /c1 show all > "$base/controller_restored.txt"
ps3cli /c1 /vall show all > "$base/vd_restored.txt"
ps3cli /c1 /e65 /s6 show all > "$base/disk_restored.txt"
ps3cli /c1 /e65 /s6 show smart > "$base/smart_restored.txt"
ps3cli /c1 /e65 /sall show all > "$base/pd_restored.txt"
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$base/lsblk_restored.txt"
lsscsi > "$base/lsscsi_restored.txt"
dmesg --time-format iso > "$base/dmesg_final.txt"
cp -p /var/log/messages "$base/messages_final.txt"
ipmitool sel elist > "$base/sel_final.txt"
ipmitool mc info > "$base/bmc_final.txt"
printf '\nRESTORED_READBACK\n'
grep -E 'Controller Status|Virtual Drives Count|Physical Drives Count' "$base/controller_restored.txt"
grep -E 'SN +=|Firmware Revision|Media Error Count|Other Error Count|Predictive Failure Count|\|65:6' "$base/disk_restored.txt"
grep -E '^ *\|[0-9]+/[0-9]+' "$base/controller_restored.txt"
