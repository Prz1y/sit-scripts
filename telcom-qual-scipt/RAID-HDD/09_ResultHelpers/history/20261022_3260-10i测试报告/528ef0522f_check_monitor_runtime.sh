#!/bin/bash
set -eu
base=/root/ps3cli_erase_patrol_20261013_1728
tmux has-session -t ps3cli_erase_patrol_20261013
ps -eo pid,ppid,stat,args | grep -E '[m]onitor_erase_patrol.sh|[s]leep 600'
if [[ -f "$base/monitor/exit.txt" ]];then echo 'MONITOR_EXIT_PRESENT';cat "$base/monitor/exit.txt";exit 2;fi
file="$base/monitor/events_20261013_174653.txt"
[[ -s "$file" ]]
tail -7 "$file"
echo 'BACKGROUND_MONITOR_RUNNING=YES'