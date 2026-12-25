#!/bin/bash
set -uo pipefail
base=/root/raid10i_sixcases_20261015
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
date -Is
if [[ -f "$base/ready_worker_exit.txt" ]]; then cat "$base/ready_worker_exit.txt"; fi
tail -n 55 "$base/cc_patrol_ready_worker.txt"
