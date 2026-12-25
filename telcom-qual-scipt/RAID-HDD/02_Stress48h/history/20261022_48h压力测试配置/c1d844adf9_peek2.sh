#!/bin/bash
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
tail -3 monitor/samples.log
ls -l monitor/ | tail -8
tmux ls 2>&1
pgrep -af '[w]atch_stress.sh' || echo NO_WATCHER
