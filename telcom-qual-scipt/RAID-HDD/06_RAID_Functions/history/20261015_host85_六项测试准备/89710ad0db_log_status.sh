#!/bin/bash
set -uo pipefail
base=/root/raid10i_sixcases_20261015/20_logs
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
date -Is
if [[ -f "$base/worker_exit.txt" ]]; then printf 'WORKER_EXIT='; cat "$base/worker_exit.txt"; fi
if [[ -f "$base/results.tsv" ]]; then cat "$base/results.tsv"; fi
tail -n 12 "$base/worker.txt"
find "$base/files" -type f -printf '%f %s bytes\n'
