#!/bin/bash
set -euo pipefail
for s in 3 4 5 6 7; do
  f=/root/raid10i_item10_os_20261020/t1_offline_s${s}.sh
  sed -i "s@(Offln|Offline) \"\$out/target_after.txt\"@(Offln|Offline)' \"\$out/target_after.txt\"@" "$f"
  bash -n "$f" && echo "OK_S${s}"
done
