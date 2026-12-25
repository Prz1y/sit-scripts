#!/bin/bash
set -u
date -Is
base=/root/raid10i_supercap_20261020/single_host
if [[ -f "$base/exit.txt" ]]; then
  printf 'INPUT_PROCESS_EXIT='; cat "$base/exit.txt"
  cat "$base/input.md5"
  stat -c '%n %s bytes' /home/raid10i_supercap_20261020/cardA/single_host/in_1
  tail -c 700 "$base/console.txt"
else
  echo INPUT_STILL_RUNNING
  pgrep -ax dd || true
  tail -c 400 "$base/console.txt"
fi
