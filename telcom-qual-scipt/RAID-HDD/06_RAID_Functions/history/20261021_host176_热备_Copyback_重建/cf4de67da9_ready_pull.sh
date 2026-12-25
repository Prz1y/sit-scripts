#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p ghs
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /v0 show all | tee ghs/v0_ready.txt
ps3cli /c1 /e65 /s4 show all | tee ghs/target_ready.txt
ps3cli /c1 /e65 /s13 show all | tee ghs/spare_ready.txt
grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Optl' ghs/v0_ready.txt
grep -E 'SN[[:space:]]*=[[:space:]]*69HV71RF' ghs/target_ready.txt
grep -E '\|65:13[[:space:]]*\|16[[:space:]]*\|GHS' ghs/spare_ready.txt
ps3cli /c1 /e65 /s4 start locate
ps3cli /c1 /e65 /s4 show locate
ipmitool sel elist > ghs/sel_ready.txt
ps3cli /c1 show events type=latest count=60 > ghs/events_ready.txt
date -Is
echo GHS_READY_TARGET_65_4_SN_69HV71RF_LOCATE_ON
