#!/bin/bash
# 只读：取回 10-15 十二盘 RAID0 轮的启动机制脚本，便于本轮直通测试复用同一跑法。
export LC_ALL=C
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  local rc=0
  "$@" || rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
  return 0
}
date -Is
b=/root/hdd_12raid0_20261015
for f in launch.sh worker.sh gate.py smoke.conf hdd_12raid0.conf; do
  echo "===== $f ====="
  run sh -c "cat $b/$f 2>/dev/null"
done
date -Is
echo PROBE_DONE
