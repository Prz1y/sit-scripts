#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s13 show all > os_io/before_pull_target.txt
ps3cli /c1 /v0 show all > os_io/before_pull_v0.txt
ps3cli /c1 show eghs > os_io/before_pull_eghs.txt
ps3cli /c1 show moveback > os_io/before_pull_moveback.txt
grep -E 'SN[[:space:]]*=[[:space:]]*66JP8LNL' os_io/before_pull_target.txt
grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Optl' os_io/before_pull_v0.txt
grep -E '\|65:5[[:space:]]*\|24[[:space:]]*\|Online' os_io/before_pull_v0.txt
kill -0 "$(cat os_io/workload/fio.pid)"
ps -p "$(cat os_io/workload/fio.pid)" -o pid,lstart,args
cat os_io/workload/fio_stderr.txt
find os_io/workload -maxdepth 1 -name '*iops*.log' -type f -exec tail -n 3 {} \;
cat os_io/observe/heartbeat.txt
ipmitool sel elist > os_io/sel_before_pull.txt
ps3cli /c1 show events type=latest count=50 > os_io/events_before_pull.txt
date -Is
echo IO_READY_FOR_PULL_65_13_SN_66JP8LNL
