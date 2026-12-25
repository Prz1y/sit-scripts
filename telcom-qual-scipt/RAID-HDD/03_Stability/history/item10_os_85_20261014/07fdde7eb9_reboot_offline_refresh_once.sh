#!/bin/bash
set -Eeuo pipefail
out=/root/ps3cli_item10_os_85_20261014/command/MEMBER/slot0/reboot_refresh
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
[[ $(cat /proc/sys/kernel/random/boot_id) == $(cat "$out/boot_id_before.txt") ]]
[[ ! -e "$out/reboot_requested_once" ]]
date -Is > "$out/reboot_requested_once"
echo REBOOT_REQUESTED_ONCE > "$out/STATUS.txt"
sync
printf 'REBOOT_REQUESTED_AT=';cat "$out/reboot_requested_once"
systemctl reboot --no-block