#!/bin/bash
set -u
date -Is
tmux list-panes -t sc13_write_single_20261020 -F '#{session_name} #{pane_pid} #{pane_current_command}' 2>&1 || true
pgrep -ax dd || true
tail -c 1700 /root/raid10i_supercap_20261020/single_host/write_console.txt
