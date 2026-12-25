#!/bin/bash
# Stop everything started by run_power_test.sh
# (fio, bmc sampler, ssj/director, ptd, ccs).
tmux kill-session -t pwrfio  2>/dev/null
tmux kill-session -t pwrmon  2>/dev/null
tmux kill-session -t pwrspec 2>/dev/null
pkill -f 'org.spec.power' 2>/dev/null
pkill -x fio 2>/dev/null
pkill -f 'ptd-linux-x86' 2>/dev/null
pkill -f 'bmc_sampler' 2>/dev/null
sleep 3
echo "leftover check (empty = clean):"
pgrep -a -x fio
pgrep -a -f 'org.spec.power'
pgrep -a -f 'ptd-linux-x86'
pgrep -a -f 'bmc_sampler'
echo "done"
