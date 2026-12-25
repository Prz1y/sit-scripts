#!/bin/bash
# 只读：48h 压力轮启动确认（会话、进程、冒烟、正式日志、监控）。
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
echo '--- state.txt ---'
cat state.txt 2>/dev/null
echo '--- tmux ---'
tmux ls 2>&1
echo '--- procs ---'
echo "FIO=$(pgrep -x fio | wc -l)"
pgrep -af '[h]dd_fio_test.sh' || echo NO_SCRIPT
echo '--- smoke verdict ---'
tail -3 smoke_verdict.txt 2>/dev/null
echo '--- formal head/tail ---'
head -2 formal.log 2>/dev/null
tail -3 formal.log 2>/dev/null
echo '--- monitor ---'
tail -2 monitor/samples.log 2>/dev/null
tail -2 monitor.log 2>/dev/null
echo '--- result dirs ---'
for d in hdd_fio_*; do [ -d "$d" ] && echo "$d json=$(ls $d/json 2>/dev/null | wc -l)"; done
date -Is
echo CHECK_DONE
