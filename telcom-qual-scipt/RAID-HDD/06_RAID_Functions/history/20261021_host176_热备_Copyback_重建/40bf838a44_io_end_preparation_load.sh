#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
fio_pid=$(cat os_io/workload/fio.pid)
[[ $(ps -p "$fio_pid" -o comm=) == fio ]]
kill -INT "$fio_pid"
for ((i=0;i<20;i++)); do [[ ! -e /proc/$fio_pid ]] && [[ -e os_io/workload/exit_code.txt ]] && break; sleep 1; done
[[ ! -e /proc/$fio_pid ]]
cat os_io/workload/exit_code.txt
mv os_io/workload os_io/preparation_load
mkdir -p os_io/workload
cat /sys/block/sdc/stat > os_io/baseline/block_stat_before.txt
date -Is
