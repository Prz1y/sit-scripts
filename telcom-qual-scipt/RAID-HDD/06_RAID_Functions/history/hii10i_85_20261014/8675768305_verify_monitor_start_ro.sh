#!/bin/bash
printf 'MONITOR_SESSION\n';tmux has-session -t item09_rebuild_85
printf 'MONITOR_PROCESS\n';ps -eo pid,ppid,args | awk '$0 ~ /bash \/root\/monitor_physical_rebuild_85.sh/ && $0 !~ /awk/ {print}'
printf 'MONITOR_INITIAL_STATE\n';cat /root/ps3cli_item09_os_85_20261014_round2/cases/rebuild_physical_pull/STATUS.txt