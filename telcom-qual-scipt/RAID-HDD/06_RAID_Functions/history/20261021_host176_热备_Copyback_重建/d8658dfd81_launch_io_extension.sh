#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if [[ -e os_io/extension/scheduler.pid ]] && kill -0 "$(cat os_io/extension/scheduler.pid)" 2>/dev/null; then echo EXTENSION_ALREADY_SCHEDULED; else
 mkdir -p os_io/extension
 nohup bash "$base/io_extend.sh" > os_io/extension/scheduler.log 2>&1 < /dev/null &
 echo "$!" > os_io/extension/scheduler.pid
fi
ps -p "$(cat os_io/extension/scheduler.pid)" -o pid,ppid,lstart,args
ps -p "$(cat os_io/workload/fio.pid)" -o pid,lstart,args
cat os_io/extension/scheduler_start.txt 2>/dev/null || true
ps3cli /c1 /e65 /s13 show rebuild
ps3cli /c1 /v0 show
cat /sys/block/sdc/stat > os_io/blockstat_continuity_latest.txt
date -Is
