#!/bin/bash
set -u
date --iso-8601=seconds
hostname
cat /sys/class/dmi/id/product_serial
uptime
printf '\nTMUX\n'
tmux list-sessions 2>&1
tmux list-panes -a -F '#S #{pane_pid} #{pane_current_command}' 2>&1
printf '\nTEST_PROCESSES\n'
ps -eo pid,ppid,etimes,stat,comm | awk 'NR==1 || /fio|ps3cli|python|bash|tmux|iperf|stress|reboot/'
printf '\nTEST_ROOTS\n'
find /root -maxdepth 2 -type d \( -iname '*fio*' -o -iname '*erase*' -o -iname '*ps3cli*' -o -iname '*cycle*' -o -iname '*raid*' -o -iname '*pressure*' -o -iname '*perf*' \) -print 2>/dev/null
