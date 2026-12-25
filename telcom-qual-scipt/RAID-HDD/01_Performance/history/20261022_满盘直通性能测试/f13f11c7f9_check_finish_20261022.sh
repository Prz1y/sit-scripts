#!/bin/bash
# 只读：直通轮进度/终态检查。
export LC_ALL=C
B=/root/hdd_jbod_20261022
cd "$B" || exit 1
date -Is
echo '=== state.txt ==='
cat state.txt 2>/dev/null
echo '=== tmux ==='
tmux ls 2>&1 || true
echo '=== procs ==='
echo "FIO_COUNT=$(pgrep -x fio | wc -l)"
pgrep -af '[h]dd_fio_test.sh' || echo NO_SCRIPT_PROC
echo '=== formal.log tail ==='
tail -8 formal.log 2>/dev/null
echo '=== worker.log tail ==='
tail -4 worker.log 2>/dev/null
echo '=== result dirs ==='
ls -d hdd_fio_* 2>/dev/null
for d in hdd_fio_*; do echo "$d json=$(ls $d/json 2>/dev/null | wc -l)"; done
date -Is
echo STATUS_DONE
