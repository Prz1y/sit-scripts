#!/bin/bash
# 只读：单盘 RAID0 轮（/root/hdd_raid0_20261022）状态。
export LC_ALL=C
B=/root/hdd_raid0_20261022
cd "$B" || exit 1
date -Is
echo '=== state.txt ==='
cat state.txt 2>/dev/null
echo '=== tmux ==='
tmux ls 2>&1 || true
echo '=== procs ==='
echo "FIO_COUNT=$(pgrep -x fio | wc -l)"
pgrep -af '[h]dd_fio_test.sh' || echo NO_SCRIPT_PROC
echo '=== smoke verdict ==='
cat smoke_verdict.txt 2>/dev/null | tail -3
echo '=== formal.log tail ==='
tail -6 formal.log 2>/dev/null
echo '=== result dirs ==='
for d in hdd_fio_*; do echo "$d json=$(ls $d/json 2>/dev/null | wc -l)"; done
date -Is
echo STATUS_DONE
