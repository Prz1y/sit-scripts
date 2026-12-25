#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/rb_io_20261022
date -Is
echo '=== graceful fio stop (flush logs) ==='
pkill -TERM -x fio || true
sleep 10
n=$(pgrep -cx fio || true)
echo "FIO_PROCS_LEFT=$n"
echo '--- fio exit files ---'
cat "$base"/rb_R*.exit 2>/dev/null || echo NO_EXIT_FILES
echo '--- fio artifacts ---'
ls -la "$base" | grep -E '\.json|\.log'
echo '=== stop sessions ==='
tmux kill-session -t rbwatch 2>/dev/null || true
tmux kill-session -t rbfio 2>/dev/null || true
tmux ls 2>&1 || echo NO_TMUX_LEFT
echo '=== final snapshots ==='
ipmitool sel elist > "$base/sel_final.txt" 2>&1
dmesg > "$base/dmesg_final.txt"
echo "SEL_FINAL_LINES=$(wc -l < "$base/sel_final.txt") DMESG_FINAL_LINES=$(wc -l < "$base/dmesg_final.txt")"
echo '=== delete VDs (restore 12 UGood) ==='
ps3cli /c1 /v2 del 2>&1 | tail -2
sleep 2
ps3cli /c1 /v1 del 2>&1 | tail -2
sleep 2
ps3cli /c1 /v0 del 2>&1 | tail -2
sleep 8
ps3cli /c1 /vall show all 2>&1 | tail -4
ps3cli /c1 /e65 /sall show 2>/dev/null | grep -E '^[[:space:]]*\|65:'
echo '=== pack evidence for fetch ==='
tar -C /root -czf /root/raid10i_supercap_20261020/rb_io_20261022_evidence.tar.gz rb_io_20261022
ls -la /root/raid10i_supercap_20261020/rb_io_20261022_evidence.tar.gz
date -Is
echo TEARDOWN_DONE
