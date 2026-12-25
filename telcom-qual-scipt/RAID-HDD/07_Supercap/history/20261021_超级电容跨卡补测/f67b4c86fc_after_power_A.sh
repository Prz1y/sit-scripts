#!/bin/bash
set -u
export LC_ALL=C
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  "$@"; rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
}
date -Is
serial=$(dmidecode -s system-serial-number)
printf 'SYSTEM_SERIAL=%s\n' "$serial"
[[ "$serial" == QMR805KC0006A ]] || exit 41
echo BOOT_ID_AFTER
new_boot=$(cat /proc/sys/kernel/random/boot_id)
printf '%s\n' "$new_boot"
old_boot=$(cat /root/raid10i_supercap_cross_20261021/power/boot_id_before.txt)
printf 'BOOT_ID_BEFORE=%s\n' "$old_boot"
[[ "$new_boot" != "$old_boot" ]] || exit 44
uptime -s
uptime
run ps3cli /c1 show preservedcache
run ps3cli /c1 /bbu show status
run ps3cli /c1 /e65 /sall show
run ps3cli /c1 /vall show
run ps3cli /c1 show events type=latest count=35
run ipmitool sel elist
date -Is
