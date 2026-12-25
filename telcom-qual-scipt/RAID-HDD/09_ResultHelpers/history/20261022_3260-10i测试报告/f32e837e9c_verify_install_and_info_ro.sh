#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
dmidecode -s system-serial-number
ps -eo pid,comm | awk '$2 ~ /^(fio|ps3cli|hdparm|stressapptest|memtester|badblocks)$/ {print;found=1} END {exit found ? 20 : 0}'
printf '\nINSTALLED_BINARY\n'
command -v ps3cli
readlink -f "$(command -v ps3cli)"
ls -l "$(command -v ps3cli)"
sha256sum "$(readlink -f "$(command -v ps3cli)")"
printf '\nPACKAGE_OWNER\n'
rpm -qf "$(readlink -f "$(command -v ps3cli)")" || true
printf '\nHELP_AND_VERSION\n'
ps3cli help
printf '\nCONTROLLER_INFORMATION\n'
ps3cli /call show all
printf '\nBLOCK_DEVICES\n'
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
printf '\nACTIVE_OPERATIONS\n'
for op in bgi init cc; do ps3cli /c1 /vall show "$op";done
printf '\nBMC_ADDRESS\n'
ipmitool lan print 1 | sed -n '/IP Address Source/p;/IP Address  *:/p'
printf '\nSEL\n';ipmitool sel elist
printf '\nCREATE_DELETE_HELP\n'
ps3cli /c1 add vd help
ps3cli /c1 /v1 help
printf '\nPHYSICAL_DISK_HELP\n'
ps3cli /c1 /e65 /s6 help
printf '\nERASE_HELP\n'
ps3cli /c1 /e65 /s6 start erase help
ps3cli /c1 /v1 start erase help
printf '\nPATROL_HELP\n'
ps3cli /c1 /e65 /s6 start patrolread help
ps3cli /c1 start patrolread help
