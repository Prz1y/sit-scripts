#!/bin/bash
base=/root/ps3cli_item10_os_85_20261014
printf 'INITIAL_SESSION\n';tmux has-session -t item10_command_smoke_85 2>&1
printf 'SMOKE_RESULT\n';[[ ! -f "$base/smoke_member_slot0/result.txt" ]] || cat "$base/smoke_member_slot0/result.txt"
printf 'CURRENT_STEP\n';tail -n 12 "$base/smoke_member_slot0/terminal_raw.txt"
printf 'STATE_COMMAND_OUTPUT\n';for f in offline_pd online_force online_pd replacement_progress;do if [[ -f "$base/smoke_member_slot0/$f.txt" ]];then echo "$f";grep -E 'Status *=|Description *=|\|0:0|\|/c1/e0/s2|Failure *\|' "$base/smoke_member_slot0/$f.txt";fi;done