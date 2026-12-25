#!/bin/bash
# 只读：查看 176 上 12 盘 RAID0 轮的结果文件与是否存在 48h 压力轮残留。
export LC_ALL=C
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  local rc=0
  "$@" || rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
  return 0
}
date -Is
d=/root/hdd_12raid0_20261015/hdd_fio_20261015_154642
echo '=== 12 盘 RAID0 结果目录 ==='
run sh -c "ls -la $d | head -30"
run sh -c "ls -la $d/*.csv $d/*.xlsx $d/missing_points.txt 2>/dev/null"
run sh -c "wc -l $d/missing_points.txt 2>/dev/null"
run sh -c "head -3 $d/summary_multi.csv 2>/dev/null"
run sh -c "ls $d/json 2>/dev/null | wc -l; ls $d | wc -l"
echo '=== 是否跑过 48h/压力轮 ==='
run sh -c "find /root -maxdepth 3 -iname '*48h*' -o -maxdepth 3 -iname '*stress*' 2>/dev/null | head -10"
run sh -c "grep -aiE '48h|172800|stress' /root/.bash_history 2>/dev/null | tail -10"
echo '=== 四 VD 轮结果目录 ==='
run sh -c "ls -la /root/hdd_vd_perf/hdd_fio_20261014_165019 | head -20"
run sh -c "ls /root/hdd_vd_perf/*.log 2>/dev/null | head; tail -6 /root/hdd_vd_perf/launch_full.log 2>/dev/null"
echo '=== 12 VD 创建目录 ==='
run sh -c "ls -la /root/raid0_12vd_20261015 | head -15"
date -Is
echo PROBE_DONE
