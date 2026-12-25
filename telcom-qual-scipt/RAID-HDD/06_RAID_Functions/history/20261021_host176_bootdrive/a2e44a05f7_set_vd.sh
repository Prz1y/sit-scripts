#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_bootdrive_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
set -x
ps3cli /c1 show bootdrive
ps3cli /c1 /v11 set bootdrive=on
ps3cli /c1 show bootdrive | tee bootdrive_on.txt
ps3cli /c1 /v11 set bootdrive=off
ps3cli /c1 show bootdrive | tee bootdrive_off.txt
ps3cli /c1 /v11 set bootdrive=on
ps3cli /c1 show bootdrive | tee bootdrive_before_reboot.txt
ps3cli /c1 /v11 show all
cat /proc/sys/kernel/random/boot_id | tee boot_id_before.txt
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL
sync
