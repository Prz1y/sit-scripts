#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s12 show all | tee copyback/before_move_s12.txt
ps3cli /c1 /v0 show all | tee copyback/before_move_v0.txt
ps3cli /c1 /e65 /sall show > copyback/before_move_pds.txt
grep -E 'SN[[:space:]]*=[[:space:]]*66J94GML' copyback/before_move_s12.txt
grep -E '\|65:12[[:space:]]*\|15[[:space:]]*\|UGood' copyback/before_move_s12.txt
grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Optl' copyback/before_move_v0.txt
! grep -E '\|65:4[[:space:]]*\|' copyback/before_move_pds.txt
ps3cli /c1 /e65 /s12 abort locate
ps -p "$(cat ghs/observer.pid)" -o pid,ppid,lstart,args
cat ghs/observe/heartbeat.txt
ipmitool sel elist > copyback/sel_before_move.txt
ps3cli /c1 show events type=latest count=60 > copyback/events_before_move.txt
date -Is
echo READY_MOVE_65_12_SN_66J94GML_TO_EMPTY_65_4
