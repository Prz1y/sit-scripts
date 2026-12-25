#!/bin/bash
# 只读：取 10-15 十二盘单盘 RAID0 轮的建阵列脚本与写缓存处理方式，供本轮复用。
export LC_ALL=C
B=/root/hdd_12raid0_20261015
D=/root/raid0_12vd_20261015
date -Is
echo '===== execute.sh ====='
cat "$D/execute.sh" 2>/dev/null
echo '===== create.txt ====='
cat "$D/create.txt" 2>/dev/null
echo '===== execution.txt（截断） ====='
head -30 "$D/execution.txt" 2>/dev/null
echo '===== pd_before 中的 Write Cache 行 ====='
grep -n 'Write Cache' "$B/baseline/pd_before.txt" | head -15
echo '===== 旧轮 ps3cli.log 中 jbod/writecache 命令 ====='
grep -aiE 'writecache|set jbod' "$B/ps3cli.log" | head -20
echo '===== 旧轮 vd_before 片段 ====='
head -40 "$B/baseline/vd_before.txt" 2>/dev/null
date -Is
echo PROBE_DONE
