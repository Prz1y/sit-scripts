#!/bin/bash
set -u
date -Is
base=/root/raid10i_supercap_cross_20261021
if [[ -f "$base/read_B/process_exit.txt" ]]; then
  printf 'READ_B_EXIT=';cat "$base/read_B/process_exit.txt"
  [[ ! -f "$base/read_B/out_2.md5" ]] || cat "$base/read_B/out_2.md5"
else
  pgrep -ax dd || true
fi
tail -c 850 "$base/read_B/console.txt"
stat -c '%n %s bytes' /home/raid10i_supercap_cross_20261021/cardB/in_2 2>/dev/null || true
tail -c 400 "$base/scp_input_A_to_B.txt" 2>/dev/null || true
