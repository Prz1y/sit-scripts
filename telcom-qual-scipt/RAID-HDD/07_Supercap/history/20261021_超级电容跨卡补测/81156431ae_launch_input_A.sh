#!/bin/bash
set -Eeuo pipefail
base=/root/raid10i_supercap_cross_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
mkdir -p "$base/input"
[[ ! -e "$base/input/process_exit.txt" ]]
bash -n "$base/prepare_input_A.sh"
tmux new-session -d -s sc13_cross_input_20261021 "bash $base/prepare_input_A.sh > $base/input/console.txt 2>&1; printf '%s\\n' \"\$?\" > $base/input/process_exit.txt"
tmux list-panes -t sc13_cross_input_20261021 -F '#{session_name} #{pane_pid} #{pane_current_command}'
sleep 2
pgrep -ax dd
tail -c 500 "$base/input/console.txt"
