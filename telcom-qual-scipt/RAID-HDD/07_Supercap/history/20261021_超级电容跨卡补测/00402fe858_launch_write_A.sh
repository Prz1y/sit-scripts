#!/bin/bash
set -Eeuo pipefail
base=/root/raid10i_supercap_cross_20261021
session=sc13_cross_write_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
[[ ! -e "$base/write/process_exit.txt" ]]
bash -n "$base/write_A.sh"
tmux new-session -d -s "$session" "bash $base/write_A.sh > $base/write_console.txt 2>&1; code=\$?; mkdir -p $base/write; printf '%s\\n' \"\$code\" > $base/write/process_exit.txt"
echo TMUX_SESSION_STARTED=$session
tmux list-panes -t "$session" -F 'PANE_PID=#{pane_pid} COMMAND=#{pane_current_command}'
for ((i=0;i<600;i++)); do
  if [[ -e "$base/write/process_exit.txt" ]]; then
    cat "$base/write_console.txt"
    printf 'WRITE_PROCESS_EXIT='; cat "$base/write/process_exit.txt"
    exit "$(cat "$base/write/process_exit.txt")"
  fi
  sleep 1
done
echo WRITE_STILL_RUNNING_TIMEOUT
exit 44
