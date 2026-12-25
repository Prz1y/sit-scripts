#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item10_os_85_20261014
out="$base/command/MEMBER/slot0/reboot_refresh"
mkdir -p "$out"
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
date -Is > "$out/pre_observed_at.txt"
cat /proc/sys/kernel/random/boot_id > "$out/boot_id_before.txt"
ps3cli /c1 show all > "$out/controller_before.txt"
grep -q 'PCI Address *= *0000:41:00.1' "$out/controller_before.txt"
grep -q 'Auto Rebuild *= *Off' "$out/controller_before.txt"
ps3cli /c1 /e0 /s0 show all > "$out/pd_before.txt"
grep -q 'SN *= *PPH9YBXP' "$out/pd_before.txt"
grep -Eq '\|0:0 *\|[0-9]+ *\|Offline' "$out/pd_before.txt"
ps3cli /c1 /v0 show all > "$out/vd_before.txt"
grep -q 'I10_SINGLE_R1' "$out/vd_before.txt"
grep -Eq '\|0/0 *\|RAID1 *\|Dgrd' "$out/vd_before.txt"
ps3cli /c1 /e0 /s2 show all > "$out/spare_before.txt"
grep -Eq '\|0:2 *\|[0-9]+ *\|GHS' "$out/spare_before.txt"
ps3cli /c1 /vall show bgi > "$out/bgi_before.txt"
ps3cli /c1 /vall show init > "$out/init_before.txt"
ps3cli /c1 /e0 /sall show erase > "$out/erase_before.txt"
for f in bgi init erase;do if grep -q '|In Progress' "$out/${f}_before.txt";then echo STOP_ACTIVE_OPERATION;exit 6;fi;done
ipmitool sel elist > "$out/sel_before.txt"
lsblk -o NAME,TYPE,SIZE,MODEL,MOUNTPOINTS > "$out/lsblk_before.txt"
printf 'BOOT_ID_BEFORE=';cat "$out/boot_id_before.txt"
printf '\nPD_BEFORE\n';grep -E '\|0:0|SN *=' "$out/pd_before.txt"
printf '\nVD_BEFORE\n';grep -E '\|0/0' "$out/vd_before.txt"
printf '\nREBUILD_POLICY\n';grep 'Auto Rebuild' "$out/controller_before.txt"
printf '\nSPARE_BEFORE\n';grep -E '\|0:2' "$out/spare_before.txt"
echo PRE_REBOOT_STATE_CAPTURED > "$out/STATUS.txt"