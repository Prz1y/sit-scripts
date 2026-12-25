#!/bin/bash
set -eu
export LC_ALL=C
base=/root/ps3cli_erase_patrol_20261013_1728
printf '\nCURRENT_TIME\n';date -Is
printf '\nMONITOR\n'
tmux has-session -t ps3cli_erase_patrol_20261013 2>/dev/null && echo TMUX_ACTIVE || true
if [[ -f "$base/monitor/exit.txt" ]];then cat "$base/monitor/exit.txt" "$base/monitor/end.txt";fi
printf '\nCOMPLETION_FILES\n'
find "$base/completed" -maxdepth 1 -type f -printf '%f\n'
for file in physical_erase.txt patrol_iteration.txt restoration_time.txt patrol_completion_time.txt;do
 if [[ -f "$base/completed/$file" ]];then echo "FILE=$file";cat "$base/completed/$file";fi
done
printf '\nERASE_CURRENT\n';ps3cli /c1 /e65 /s6 show erase
printf '\nPATROL_CURRENT\n';ps3cli /c1 show patrolread
ps3cli /c1 /e65 /sall show patrolread
printf '\nVD_CURRENT\n';ps3cli /c1 /vall show
printf '\nLATEST_SAVED_PROGRESS\n'
find "$base/monitor" -maxdepth 1 -name 'erase_*.txt' -printf '%f\n' | sort | tail -1