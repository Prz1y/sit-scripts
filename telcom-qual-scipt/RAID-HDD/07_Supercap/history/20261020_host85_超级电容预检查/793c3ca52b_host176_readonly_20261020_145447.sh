#!/bin/bash
set -u
export LC_ALL=C
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]] || exit 41
echo ACTIVE_TEST_PROCESSES
ps -eo pid,comm,args | awk '$2 ~ /^(fio|dd|badblocks|stressapptest|memtester)$/ {print}'
echo 'COMMAND: lspci -Dnn'
lspci -Dnn | grep -Ei 'RAID|SAS|SCSI|1ff2'
echo 'COMMAND: ps3cli /call show'
ps3cli /call show
echo 'COMMAND: ps3cli /c1 /bbu show status'
ps3cli /c1 /bbu show status
echo 'COMMAND: ps3cli /c1 /vall show'
ps3cli /c1 /vall show
echo 'COMMAND: ps3cli /c1 show cacheflushint'
ps3cli /c1 show cacheflushint
