#!/bin/bash
# 只读：确认直通轮已正常启动（tmux/进程/冒烟与正式日志）。
export LC_ALL=C
B=/root/hdd_jbod_20261022
cd "$B" || exit 1
date -Is
echo '=== tmux ==='
tmux ls 2>&1 || true
echo '=== state.txt ==='
cat state.txt 2>/dev/null
echo '=== processes ==='
pgrep -x fio | wc -l
pgrep -af '[h]dd_fio_test.sh' || echo NO_SCRIPT_PROC
echo '=== smoke.log tail ==='
tail -12 smoke.log 2>/dev/null
echo '=== smoke verdict ==='
cat smoke_verdict.txt 2>/dev/null
echo '=== formal.log tail ==='
tail -6 formal.log 2>/dev/null
echo '=== worker.log ==='
tail -5 worker.log 2>/dev/null
echo '=== result dirs ==='
ls -d hdd_fio_* 2>/dev/null
date -Is
echo STATUS_DONE
