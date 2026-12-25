#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /v0 show | tee ghs/before_pull_v0.txt
ps3cli /c1 /e65 /s4 show all > ghs/before_pull_s4.txt
ps3cli /c1 /e65 /s13 show | tee ghs/before_pull_spare.txt
grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Optl' ghs/before_pull_v0.txt
grep -E 'SN[[:space:]]*=[[:space:]]*69HV71RF' ghs/before_pull_s4.txt
grep -E '\|65:13[[:space:]]*\|16[[:space:]]*\|GHS' ghs/before_pull_spare.txt
ps3cli /c1 /e65 /s4 abort locate
ps -p "$(cat ghs/observer.pid)" -o pid,ppid,lstart,args
cat ghs/observe/heartbeat.txt
ipmitool sel elist > ghs/sel_immediately_before_pull.txt
ps3cli /c1 show events type=latest count=50 > ghs/events_immediately_before_pull.txt
date -Is
echo READY_FOR_PHYSICAL_PULL_65_4_SN_69HV71RF
