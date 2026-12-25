#!/bin/bash
set -eu
base=/root/ps3cli_erase_patrol_20261013_1728
bash -n "$base/monitor_erase_patrol.sh"
if tmux has-session -t ps3cli_erase_patrol_20261013 2>/dev/null;then exit 3;fi
tmux new-session -d -s ps3cli_erase_patrol_20261013 "bash $base/monitor_erase_patrol.sh"
sleep 6
tmux list-sessions
pgrep -af '^bash /root/ps3cli_erase_patrol_20261013_1728/monitor_erase_patrol.sh$'
tail -85 "$base/monitor/terminal_raw.txt"