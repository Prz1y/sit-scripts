#!/bin/bash
# 监控脚本升级到 v3 并清理超大事件日志转储，不影响正在跑的 fio 主会话。
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
S=/root/raid10i_supercap_20261020
cp -f "$S/watch_stress.sh" ./watch_stress.sh && echo REPLACED_V3
bash -n watch_stress.sh && echo SYNTAX_OK
if [ -f monitor/events_snapshot.txt ]; then
  sz=$(stat -c%s monitor/events_snapshot.txt)
  rm -f monitor/events_snapshot.txt && echo "REMOVED_EVENTS_DUMP_BYTES=$sz"
fi
if tmux has-session -t stress_watch 2>/dev/null; then tmux kill-session -t stress_watch && echo KILLED_OLD_WATCH; fi
echo "# v3 sampler (no full event dump) at $(date -Is)" >> monitor/samples.log
tmux new-session -d -s stress_watch 'cd /root/hdd_stress_20261022 && bash watch_stress.sh > monitor.log 2>&1'
sleep 6
tail -2 monitor/samples.log
df -h / | tail -1
echo "FIO=$(pgrep -x fio | wc -l)"
date -Is
echo WATCH_V3_STARTED
