#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_bootdrive_jbod_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
udevadm settle --timeout=20
set -x
ps3cli /c1 /e65 /s15 set bootdrive=on
ps3cli /c1 show bootdrive | tee bootdrive_on.txt
ps3cli /c1 /e65 /s15 set bootdrive=off
ps3cli /c1 show bootdrive | tee bootdrive_off.txt
ps3cli /c1 /e65 /s15 set bootdrive=on
ps3cli /c1 show bootdrive | tee bootdrive_before_reboot.txt
cat /proc/sys/kernel/random/boot_id | tee boot_id_before.txt
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL,WWN
for p in /sys/class/scsi_generic/sg*; do echo "SG=$(basename "$p") PATH=$(readlink -f "$p/device") BLOCK=$(ls "$p/device/block" 2>/dev/null | tr '\n' ' ')"; done
sync
