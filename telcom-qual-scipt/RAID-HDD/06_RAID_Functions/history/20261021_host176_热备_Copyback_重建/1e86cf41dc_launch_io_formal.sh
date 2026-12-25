#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
! pgrep -x fio
nohup bash "$base/io_worker_formal.sh" > os_io/workload/runner.log 2>&1 < /dev/null &
echo "$!" > os_io/workload/runner.pid
sleep 5
ps -p "$(cat os_io/workload/runner.pid)" -o pid,ppid,lstart,args
ps -p "$(cat os_io/workload/fio.pid)" -o pid,ppid,lstart,args
cat os_io/workload/start.txt
cat /sys/block/sdc/stat > os_io/workload/block_stat_running.txt
python3 - <<'PY'
from pathlib import Path
b=list(map(int,Path('os_io/baseline/block_stat_before.txt').read_text().split()));a=list(map(int,Path('os_io/workload/block_stat_running.txt').read_text().split()))
assert a[0]>b[0] and a[4]>b[4],(b,a)
print('IO_VERIFIED: read_ios_delta='+str(a[0]-b[0])+' write_ios_delta='+str(a[4]-b[4]))
PY
cat os_io/workload/fio_stderr.txt
date -Is
