#!/bin/bash
# 只读+重启监控会话：不动正在跑的 fio 主会话，只替换监控采样器。
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
S=/root/raid10i_supercap_20261020
cp -f "$S/watch_stress.sh" ./watch_stress.sh && echo REPLACED
bash -n watch_stress.sh && echo SYNTAX_OK
if tmux has-session -t stress_watch 2>/dev/null; then tmux kill-session -t stress_watch && echo KILLED_OLD_WATCH; fi
echo "# switched to v2 sampler at $(date -Is)" >> monitor/samples.log
tmux new-session -d -s stress_watch 'cd /root/hdd_stress_20261022 && bash watch_stress.sh > monitor.log 2>&1'
sleep 3
tmux ls 2>&1
echo "FIO=$(pgrep -x fio | wc -l)"
tail -2 monitor/samples.log
date -Is
echo WATCH_RESTARTED
