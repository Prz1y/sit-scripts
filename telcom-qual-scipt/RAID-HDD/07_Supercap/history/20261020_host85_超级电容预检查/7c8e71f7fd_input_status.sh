#!/bin/bash
set -uo pipefail
base=/root/raid10i_supercap_20261020/input
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
date -Is
tmux list-panes -t sc_input_20261020 -F '#{pane_pid} #{pane_current_command}' 2>/dev/null || true
if [[ -f "$base/exit.txt" ]]; then printf 'INPUT_EXIT='; cat "$base/exit.txt"; fi
tail -c 1300 "$base/terminal.txt"
stat -c 'INPUT_BYTES=%s' /home/raid10i_supercap_20261020/cardA/in_1
