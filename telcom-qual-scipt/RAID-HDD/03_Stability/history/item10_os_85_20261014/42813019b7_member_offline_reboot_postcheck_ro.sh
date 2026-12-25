#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
out=/root/ps3cli_item10_os_85_20261014/command/MEMBER/slot0/reboot_refresh
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
cat /proc/sys/kernel/random/boot_id > "$out/boot_id_after.txt"
[[ $(cat "$out/boot_id_after.txt") != $(cat "$out/boot_id_before.txt") ]]
date -Is > "$out/post_observed_at.txt"
uptime -s > "$out/boot_time_after.txt"
ps3cli /c1 show all > "$out/controller_after.txt"
grep -q 'PCI Address *= *0000:41:00.1' "$out/controller_after.txt"
ps3cli /c1 /e0 /s0 show all > "$out/pd_after.txt"
grep -q 'SN *= *PPH9YBXP' "$out/pd_after.txt"
ps3cli /c1 /v0 show all > "$out/vd_after.txt"
ps3cli /c1 /e0 /s2 show all > "$out/spare_after.txt"
ipmitool sel elist > "$out/sel_after.txt"
printf 'BOOT_ID_BEFORE=';cat "$out/boot_id_before.txt"
printf 'BOOT_ID_AFTER=';cat "$out/boot_id_after.txt"
printf 'BOOT_TIME_AFTER=';cat "$out/boot_time_after.txt"
printf '\nPD_AFTER\n';grep -E '\|0:0|SN *=' "$out/pd_after.txt"
printf '\nVD_AFTER\n';grep -E '\|0/0' "$out/vd_after.txt"
printf '\nPOLICY_AFTER\n';grep 'Auto Rebuild' "$out/controller_after.txt"
printf '\nSPARE_AFTER\n';grep -E '\|0:2' "$out/spare_after.txt"
if grep -Eq '\|0:0 *\|[0-9]+ *\|Offline' "$out/pd_after.txt" && grep -Eq '\|0/0 *\|RAID1 *\|Dgrd' "$out/vd_after.txt" && grep -q 'Auto Rebuild *= *Off' "$out/controller_after.txt";then
 echo REBOOT_ONCE_VERIFIED_OFFLINE_PRESERVED > "$out/STATUS.txt"
 echo 'REBOOT=VERIFIED;OFFLINE_PRESERVED=YES;RAID1=Dgrd;AUTOREBUILD=Off'
else
 echo REBOOT_VERIFIED_STATE_CHANGED_REVIEW > "$out/STATUS.txt"
 echo 'REBOOT=VERIFIED;STATE_REQUIRES_REVIEW'
fi