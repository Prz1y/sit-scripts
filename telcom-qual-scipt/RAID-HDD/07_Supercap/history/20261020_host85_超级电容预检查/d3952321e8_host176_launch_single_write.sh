#!/bin/bash
set -Eeuo pipefail
base=/root/raid10i_supercap_20261020/single_host
session=sc13_write_single_20261020
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
[[ ! -e "$base/write/process_exit.txt" ]]
for ((j=0;j<120;j++)); do
  [[ -f "$base/exit.txt" ]] && break
  sleep 1
done
[[ $(cat "$base/exit.txt") == 0 ]]
bash -n "/root/raid10i_supercap_20261020/host176_write_single_16g.sh"
tmux new-session -d -s "$session" "bash /root/raid10i_supercap_20261020/host176_write_single_16g.sh > $base/write_console.txt 2>&1; code=\$?; mkdir -p $base/write; printf '%s\\n' \"\$code\" > $base/write/process_exit.txt"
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
