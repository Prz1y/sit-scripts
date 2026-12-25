#!/bin/bash
# 立即停止误启动的 48h 压力轮，保留现场证据；不删除 VD、不改阵列配置。
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
echo '=== 停止前状态 ==='
cat state.txt 2>/dev/null
echo "FIO_BEFORE=$(pgrep -x fio | wc -l)"
for d in hdd_fio_*; do [ -d "$d" ] && echo "$d json=$(ls $d/json 2>/dev/null | wc -l)"; done

echo '=== 结束 tmux 会话 ==='
for s in hdd_stress_20261022 stress_watch; do
  if tmux has-session -t "$s" 2>/dev/null; then tmux kill-session -t "$s" && echo "KILLED $s"; else echo "NO_SESSION $s"; fi
done

echo '=== 终止残留 fio / 测试脚本 ==='
pkill -f '[h]dd_fio_test.sh' 2>/dev/null && echo KILLED_SCRIPT || echo NO_SCRIPT
sleep 2
pkill -x fio 2>/dev/null && echo KILLED_FIO || echo NO_FIO
sleep 3
echo "FIO_AFTER=$(pgrep -x fio | wc -l)"
pgrep -af '[h]dd_fio_test.sh' || echo NO_SCRIPT_AFTER

echo '=== 停止后回读（阵列配置保持） ==='
ps3cli /c1 /vall show all 2>&1 | grep -E '^\s*\|[0-9]+/[0-9]+|Active Operations'
ps3cli /c1 /e65 /sall show 2>&1 | grep -cE '\|\s*65:[0-9]+.*Online' | sed 's/^/ONLINE_PD=/'
echo "STOPPED_AT=$(date -Is)" >> state.txt
date -Is
echo STOP_DONE
