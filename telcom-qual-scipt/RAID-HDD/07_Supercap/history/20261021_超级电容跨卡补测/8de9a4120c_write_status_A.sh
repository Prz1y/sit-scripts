#!/bin/bash
set -u
date -Is
tmux list-panes -t sc13_cross_write_20261021 -F '#{session_name} #{pane_pid} #{pane_current_command}' 2>&1 || true
pgrep -ax dd || true
tail -c 1700 /root/raid10i_supercap_cross_20261021/write_console.txt
