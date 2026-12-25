#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_prereq_20261020
case_dir=$base/sel_preconditions
mkdir -p "$case_dir"
exec > >(tee "$case_dir/precheck.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
date -Is
ps3cli /c1 set patrolread mode=auto starttime=2026-10-22,00 maxconcurrentpd=4 uncfgareas=on
ps3cli /c1 show patrolread
ipmitool sel info
ipmitool mc getenables
ipmitool sdr elist all | grep -Ei 'BPDISK|RAID|Stor|Drive|SAS'
ipmitool sdr get BPDISK9_Status
ipmitool sensor get BPDISK9_Status
ipmitool sel elist > "$case_dir/sel_before.txt"
ps3cli /c1 /vall show all > "$case_dir/vds_before.txt"
ps3cli /c1 /e0 /sall show > "$case_dir/pds_before.txt"
ps3cli /c1 /e0 /s0 set offline help
ps3cli /c1 /e0 /s0 set online help
