#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
mkdir -p os_io/workload
date -Is > os_io/workload/start.txt
set +e
fio --name=raid1_rebuild_io --filename=/dev/sdc --ioengine=libaio --direct=1 --rw=randrw --rwmixread=70 --bs=128k --iodepth=16 --rate_iops=50 --numjobs=1 --size=8G --time_based --runtime=1800 --group_reporting --exitall_on_error=1 --write_bw_log="$base/os_io/workload/bw" --write_iops_log="$base/os_io/workload/iops" --write_lat_log="$base/os_io/workload/lat" --log_avg_msec=1000 --output-format=json --output="$base/os_io/workload/fio.json" > os_io/workload/fio_stdout.txt 2> os_io/workload/fio_stderr.txt &
fio_pid=$!
echo "$fio_pid" > os_io/workload/fio.pid
wait "$fio_pid"
rc=$?
printf '%s\n' "$rc" > os_io/workload/exit_code.txt
date -Is > os_io/workload/end.txt
exit "$rc"
