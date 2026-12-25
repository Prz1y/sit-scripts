#!/bin/bash
set -u
date -Is
base=/root/raid10i_supercap_cross_20261021/recovery
pgrep -ax dd || true
if [[ -f "$base/process_exit.txt" ]]; then
  printf 'RECOVERY_PROCESS_EXIT='; cat "$base/process_exit.txt"
  [[ ! -f "$base/md5.txt" ]] || cat "$base/md5.txt"
fi
tail -c 1600 "$base/console.txt"
