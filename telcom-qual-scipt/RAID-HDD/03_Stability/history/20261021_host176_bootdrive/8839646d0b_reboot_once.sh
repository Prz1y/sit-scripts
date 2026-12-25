#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_bootdrive_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
[[ $(cat /proc/sys/kernel/random/boot_id) == $(cat boot_id_before.txt) ]]
[[ ! -e reboot_requested_once ]]
ps3cli /c1 show bootdrive | tee reboot_gate.txt
grep -q 'VD:11' reboot_gate.txt
! pgrep -x fio
! pgrep -x dd
! lsblk -nr -o MOUNTPOINT /dev/sdk | grep -q '[^[:space:]]'
date -Is | tee reboot_requested_once
sync
systemctl reboot
