#!/bin/bash
set -u
date -Is
base=/root/raid10i_supercap_cross_20261021/input
if [[ -f "$base/process_exit.txt" ]]; then
  printf 'INPUT_EXIT='; cat "$base/process_exit.txt"
  cat "$base/input.md5"
  stat -c '%n %s bytes' /home/raid10i_supercap_cross_20261021/cardA/in_1
fi
pgrep -ax dd || true
tail -c 700 "$base/console.txt"
