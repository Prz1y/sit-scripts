#!/bin/bash
# 只读：单盘 RAID0 轮进度与实测节拍（判断 RUNTIME 是否按 300s 生效）。
export LC_ALL=C
B=/root/hdd_raid0_20261022
cd "$B" || exit 1
date -Is
echo '=== state.txt ==='
cat state.txt 2>/dev/null
echo '=== formal.log head/tail ==='
head -3 formal.log 2>/dev/null
grep -c '^\[.*\] DONE' formal.log 2>/dev/null | sed 's/^/DONE_LINES=/'
tail -4 formal.log 2>/dev/null
echo '=== 已完成点数 ==='
ls hdd_fio_20261022_203611/json 2>/dev/null | wc -l
echo '=== 已生效正式参数（jobfile 抽样） ==='
f=$(ls hdd_fio_20261022_203611/jobfile/*.fio 2>/dev/null | head -1)
echo "$f"; grep -E 'runtime|ramp_time|bs=|numjobs|iodepth' "$f" 2>/dev/null | head -8
echo '=== fio 进程 ==='
echo "FIO_COUNT=$(pgrep -x fio | wc -l)"
date -Is
echo STATUS_DONE
