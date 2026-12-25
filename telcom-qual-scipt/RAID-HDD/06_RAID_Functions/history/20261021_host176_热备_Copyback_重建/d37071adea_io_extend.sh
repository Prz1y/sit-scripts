#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
mkdir -p os_io/extension
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is > os_io/extension/scheduler_start.txt
start=$(date -d "$(cat os_io/workload/start.txt)" +%s)
deadline=$((start+1750))
while (( $(date +%s) < deadline )); do
 kill -0 "$(cat os_io/workload/fio.pid)" || { echo ORIGINAL_FIO_ENDED_BEFORE_HANDOFF > os_io/extension/scheduler_error.txt; exit 42; }
 sleep 5
done
ps3cli /c1 /v0 show all > os_io/extension/target_gate.txt
grep -Fq 22a5000155f71d1a os_io/extension/target_gate.txt
grep -Eq 'OS Drive Name[[:space:]]*=[[:space:]]*/dev/sdc' os_io/extension/target_gate.txt
[[ $(cat /sys/class/block/sdc/size) == 67108864 ]]
date -Is > os_io/extension/start.txt
set +e
fio --name=raid1_rebuild_io_extension --filename=/dev/sdc --ioengine=libaio --direct=1 --rw=randrw --rwmixread=70 --bs=128k --iodepth=16 --rate_iops=50 --numjobs=1 --offset=8G --size=8G --time_based --runtime=7200 --group_reporting --exitall_on_error=1 --write_bw_log="$base/os_io/extension/bw" --write_iops_log="$base/os_io/extension/iops" --write_lat_log="$base/os_io/extension/lat" --log_avg_msec=1000 --output-format=json --output="$base/os_io/extension/fio.json" > os_io/extension/fio_stdout.txt 2> os_io/extension/fio_stderr.txt &
fio_pid=$!
echo "$fio_pid" > os_io/extension/fio.pid
wait "$fio_pid"
rc=$?
printf '%s\n' "$rc" > os_io/extension/exit_code.txt
date -Is > os_io/extension/end.txt
exit "$rc"
