#!/bin/bash
set -u
export LC_ALL=C
run() {
    printf '\n[SECTION %s]\n' "$1"
    shift
    printf 'COMMAND:'
    printf ' %q' "$@"
    printf '\n'
    "$@" 2>&1
    rc=$?
    printf 'EXIT_CODE=%s\n' "$rc"
}
run timestamp date --iso-8601=seconds
run hostname hostname
run serial dmidecode -s system-serial-number
run os_release cat /etc/os-release
run kernel uname -a
run cpu lscpu
run ip ip -4 -brief address
run boot_time uptime -s
run reboot_history last -x -n 15
run root_mount findmnt /
run disks lsblk -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINT
run cmdline cat /proc/cmdline
run grub_defaults cat /etc/default/grub
run boot_list journalctl --list-boots --no-pager
run dmesg dmesg --color=never
run journal_boot journalctl -b --no-pager -o short-iso
run bmc_lan timeout 15s ipmitool lan print 1
run bmc_sel_time timeout 15s ipmitool sel time get
run bmc_sel_info timeout 15s ipmitool sel info
run bmc_sel_entries timeout 30s ipmitool sel elist
