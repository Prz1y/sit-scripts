#!/bin/bash
set -u
export LC_ALL=C
date -Is
dmidecode -s system-serial-number
printf '\nPROCESS_GATE\n'
ps -eo pid,comm,etimes | awk '$2 ~ /^(fio|ps3cli|stressapptest|memtester|badblocks)$/ {print}'
tmux list-panes -a -F '#{session_name} #{pane_pid} #{pane_current_command}' 2>/dev/null || true
printf '\nTARGET_DISK\n'
ps3cli /c1 /e65 /s6 show all
printf '\nDISK_HELP\n'
ps3cli /c1 /e65 /s6 help
printf '\nSMART_HELP\n'
ps3cli /c1 /e65 /s6 show smart help
printf '\nSMART_OUTPUT\n'
ps3cli /c1 /e65 /s6 show smart
printf '\nSMART_SCAN\n'
smartctl --scan-open
printf '\nSMART_PASSTHROUGH\n'
smartctl -x -d megaraid,25 /dev/sdc
printf '\nACTIVE_OPERATIONS\n'
ps3cli /c1 /vall show bgi
ps3cli /c1 /vall show init
ps3cli /c1 /vall show cc
printf '\nDOWNLOAD_HELP\n'
ps3cli /c1 /e65 /s6 download help
