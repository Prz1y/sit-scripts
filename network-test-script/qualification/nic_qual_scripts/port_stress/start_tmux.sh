#!/bin/bash
# start_tmux.sh <server|client> - start 48h stress test inside tmux session "stress"
# Server runs on 169, client on 71 (default 172800s / 48h)
set -u
MODE="${1:-client}"

tmux kill-session -t stress 2>/dev/null
sleep 1
tmux new-session -d -s stress "bash /root/stress_net48.sh ${MODE}; exec bash"
sleep 2
tmux ls
echo "tmux session 'stress' started (mode=${MODE})"
