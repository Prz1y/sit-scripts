#!/bin/bash
set -Eeuo pipefail
base=/root/raid10i_supercap_cross_20261021
script=/root/raid10i_supercap_cross_20261021/read_A_recovered.sh
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
mkdir -p "$base/recovery"
[[ ! -e "$base/recovery/process_exit.txt" ]]
bash -n "$script"
tmux new-session -d -s sc13_cross_read_A_20261021 "bash $script > $base/recovery/console.txt 2>&1; printf '%s\\n' \"\$?\" > $base/recovery/process_exit.txt"
tmux list-panes -t sc13_cross_read_A_20261021 -F '#{session_name} #{pane_pid} #{pane_current_command}'
sleep 2
pgrep -ax dd || true
tail -c 600 "$base/recovery/console.txt"
