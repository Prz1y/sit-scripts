#!/bin/bash
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
cat state.txt
d=$(ls -dt hdd_fio_* | head -1)
echo "DIR=$d JSON=$(ls $d/json | wc -l)"
tail -2 formal.log
echo "--- monitor 最近 3 条 ---"; tail -3 monitor/samples.log
echo "--- alerts ---"; tail -3 monitor/alerts.log 2>/dev/null || echo NO_ALERTS
echo "FIO=$(pgrep -x fio | wc -l)"
ps3cli /c1 /vall show all 2>/dev/null | grep -E '^\s*\|[0-9]+/[0-9]+'
date -Is
