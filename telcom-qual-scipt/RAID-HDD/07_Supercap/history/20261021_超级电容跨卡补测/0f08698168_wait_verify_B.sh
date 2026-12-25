#!/bin/bash
set -u
base=/root/raid10i_supercap_cross_20261021
for ((i=0;i<60;i++)); do
  if [[ -s "$base/in_2.md5" && -f "$base/read_B/process_exit.txt" ]]; then
    bash "$base/verify_B.sh"
    exit $?
  fi
  sleep 5
done
echo CARD_B_FILES_STILL_PREPARING
exit 2
