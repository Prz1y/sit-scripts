#!/bin/bash
base=/root/ps3cli_item09_os_85_20261014_round2
printf 'SESSION\n';tmux has-session -t item09_os_85_20261014 2>&1
printf 'EXECUTION_PROCESS\n';pgrep -af '[b]ash /root/item09_os_short_85_20261014.sh'
printf 'CASE_VERDICTS\n';for file in "$base"/cases/*/result.txt;do [[ -f $file ]] && printf '%s: %s\n' "${file%/result.txt}" "$(cat "$file")";done
printf 'LATEST_OUTPUT\n';tail -n 14 "$base/terminal_raw.txt"
if [[ -f "$base/script_exit.txt" ]];then printf 'SCRIPT_EXIT=';cat "$base/script_exit.txt";fi