#!/bin/bash
set -u
export LC_ALL=C
date -Is
ps3cli /c1 /e65 /s6 show all
ps3cli /c1 show
smartctl -x -j -d sat /dev/sdc
ps3cli /c1 /e65 /s6 download src=/root/disk_fw_single_20261013_1500/PPGAWD07.fst mode=7 chunksize=1
rc=$?
printf 'DOWNLOAD_EXIT_CODE=%s\n' "$rc"
sleep 30
ps3cli /c1 /e65 /s6 show all
smartctl -x -j -d sat /dev/sdc
ipmitool sel elist
