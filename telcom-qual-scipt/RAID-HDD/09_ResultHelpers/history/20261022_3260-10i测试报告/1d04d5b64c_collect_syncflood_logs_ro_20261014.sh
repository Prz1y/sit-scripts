#!/bin/bash
set -u
export LC_ALL=C
printf '\nHOST_TIME_BOOT\n'
date -Is;uptime;uname -r;dmidecode -s system-serial-number
printf '\nBOOT_HISTORY\n'
last -x -n 15
journalctl --list-boots --no-pager | tail -8
printf '\nBMC_SEL\n'
timeout 25 ipmitool sel elist
printf '\nCURRENT_KERNEL_ERRORS\n'
dmesg --ctime | grep -Ei -B 3 -A 5 'sync.?flood|hardware error|machine check|mce:|aer:|pcie.*(error|fatal)|ps3.*(error|fail|reset|timeout)|I/O error|DID_NO_CONNECT|AMD-Vi.*(error|fault)' | tail -650
printf '\nJOURNAL_KERNEL_TEST_WINDOW\n'
timeout 35 journalctl -k --since '2026-10-13 10:00:00' --no-pager -o short-iso | grep -Ei -B 2 -A 4 'sync.?flood|hardware error|machine check|mce:|aer:|pcie.*(error|fatal)|ps3.*(error|fail|reset|timeout)|I/O error|DID_NO_CONNECT|AMD-Vi.*(error|fault)' | tail -1200
printf '\nPREVIOUS_BOOT_KERNEL_ERRORS\n'
timeout 25 journalctl -k -b -1 --no-pager -o short-iso | grep -Ei -B 2 -A 4 'sync.?flood|hardware error|machine check|mce:|aer:|pcie.*(error|fatal)|ps3.*(error|fail|reset|timeout)|I/O error|DID_NO_CONNECT' | tail -500
printf '\nMESSAGES_ERRORS\n'
for f in /var/log/messages /var/log/messages-202610*;do
 [[ -f "$f" ]] || continue
 echo "FILE=$f"
 tail -n 50000 "$f" | grep -Ei 'sync.?flood|hardware error|machine check|mce:|aer:|pcie.*(error|fatal)|ps3.*(error|fail|reset|timeout)|I/O error|DID_NO_CONNECT' | tail -350
done
printf '\nMONITOR_LAST_ACTIONS\n'
base=/root/ps3cli_erase_patrol_20261013_1728
if [[ -d "$base" ]];then
 find "$base/completed" -maxdepth 1 -type f -printf '%f\n'
 for f in "$base/monitor/exit.txt" "$base/monitor/end.txt" "$base/completed/restoration_time.txt" "$base/completed/physical_erase.txt" "$base/completed/patrol_completion_time.txt";do
 [[ -f "$f" ]] && { echo "FILE=$f";cat "$f"; }
 done
 tail -n 130 "$base/monitor/terminal_raw.txt"
fi
printf '\nPSTORE_FILES\n'
find /sys/fs/pstore /var/lib/systemd/pstore -maxdepth 1 -type f -printf '%p %s bytes\n' 2>/dev/null
exit 0