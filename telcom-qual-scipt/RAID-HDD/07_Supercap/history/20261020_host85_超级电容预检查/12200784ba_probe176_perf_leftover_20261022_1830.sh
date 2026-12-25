#!/bin/bash
# 只读：核查 176 上是否留有性能测试脚本与结果（不修改、不删除、不启动 fio）。
export LC_ALL=C
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  local rc=0
  "$@" || rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
  return 0
}
date -Is
echo '=== /root 概览 ==='
run sh -c "ls -la /root | head -60"
echo '=== 与 fio/性能相关目录 ==='
run sh -c "find /root -maxdepth 2 \( -name 'hdd*' -o -name '*fio*' -o -name '*raid0*' -o -name '*perf*' \) 2>/dev/null | head -40"
run sh -c "ls -la /root/hdd_12raid0_20261015 2>/dev/null | head -40"
echo '=== 10-15 十二盘 RAID0 轮状态 ==='
run sh -c "cat /root/hdd_12raid0_20261015/state.txt 2>/dev/null"
run sh -c "tail -20 /root/hdd_12raid0_20261015/formal.log 2>/dev/null"
run sh -c "ls /root/hdd_12raid0_20261015 | head -20"
run sh -c "find /root/hdd_12raid0_20261015 -name '*.json' 2>/dev/null | wc -l"
run sh -c "find /root -maxdepth 3 -type d -name 'hdd_fio_*' 2>/dev/null | head -20"
echo '=== 10-14 四 VD 轮 ==='
run sh -c "ls -la /root/hdd_fio_20261014* /root/hdd_vd*20261014* 2>/dev/null | head -30"
run sh -c "find /root -maxdepth 3 -name 'multi_*.json' 2>/dev/null | wc -l"
echo '=== 其他可能残留 ==='
run sh -c "ls -la /root/*.sh /root/*.conf 2>/dev/null | head -30"
run sh -c "ls -la /tmp 2>/dev/null | head -20"
run sh -c "du -sh /root/* 2>/dev/null | sort -h | tail -15"
echo '=== 历史命令中的 fio ==='
run sh -c "grep -aiE 'fio|hdd_' /root/.bash_history 2>/dev/null | tail -40"
echo '=== fio 版本与空闲空间 ==='
run sh -c "fio --version 2>/dev/null; df -h / | tail -2"
date -Is
echo PROBE_DONE
