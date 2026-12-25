#!/bin/bash
set -euo pipefail
for s in 4 5 6 7; do
  f=/root/raid10i_item10_os_20261020/t1_offline_s${s}.sh
  sed -i "s@(Dgrd|Offln|Fail)@(Dgrd|Offln|Fail|Offline)@" "$f"
  bash -n "$f" && echo "OK_S${s}"
done
