#!/bin/bash
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
cat state.txt
d=$(ls -dt hdd_fio_* | head -1)
echo "DIR=$d JSON=$(ls $d/json | wc -l) JOBFILE=$(ls $d/jobfile | wc -l)"
echo "--- 正式日志最近 ---"; tail -3 formal.log
echo "--- 本组 4 设备是否齐 ---"; ls $d/jobfile | sed 's/_sd.*//' | sort | uniq -c | tail -3
echo "FIO=$(pgrep -x fio | wc -l)"
date -Is
