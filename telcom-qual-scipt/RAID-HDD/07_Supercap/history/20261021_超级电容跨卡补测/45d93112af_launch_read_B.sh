#!/bin/bash
set -Eeuo pipefail
base=/root/raid10i_supercap_cross_20261021
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
mkdir -p "$base/read_B"
[[ ! -e "$base/read_B/process_exit.txt" ]]
bash -n "$base/read_B.sh"
tmux new-session -d -s sc13_cross_read_B_20261021 "bash $base/read_B.sh > $base/read_B/console.txt 2>&1; printf '%s\\n' \"\$?\" > $base/read_B/process_exit.txt"
tmux list-panes -t sc13_cross_read_B_20261021 -F '#{session_name} #{pane_pid} #{pane_current_command}'
sleep 2
pgrep -ax dd || true
tail -c 600 "$base/read_B/console.txt"
