#!/bin/bash
set -u
base=/root/raid10i_supercap_cross_20261021/recovery
for ((i=0;i<30;i++)); do
  if [[ -f "$base/process_exit.txt" ]]; then
    cat "$base/console.txt"
    printf 'RECOVERY_PROCESS_EXIT=';cat "$base/process_exit.txt"
    exit "$(cat "$base/process_exit.txt")"
  fi
  sleep 5
done
echo RECOVERY_STILL_RUNNING
tail -c 1000 "$base/console.txt"
exit 2
