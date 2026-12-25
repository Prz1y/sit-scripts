#!/bin/bash
# One-shot launcher for the PSU max-power qualification on SUT.
# Order: fio full stress -> BMC/NVMe sampler -> SPECpower (runspecpower.sh:
# ptd + ccs + runssj auto load levels 100..10% + active idle).
# ssj intervals are 2400 s per level (30 min stabilize + 10 min sample),
# whole run roughly 8 h -- keep the laptop sampler running the whole time.
set -u
BASE=/home/SPECpower2008-1.10
T=$BASE/test59
mkdir -p "$T/logs"

if pgrep -x fio >/dev/null; then echo "fio already running, abort"; exit 1; fi
if pgrep -f 'org.spec.power' >/dev/null; then echo "ssj already running, abort"; exit 1; fi

tmux new-session -d -s pwrfio "cd $T && fio fio_nvme_power.fio > $T/logs/fio_console.log 2>&1"
sleep 3
n=$(pgrep -xc fio)
if [ "${n:-0}" -lt 12 ]; then
    echo "FIO PROBLEM: expected >=12 fio processes, got ${n:-0}; tail of console:"
    tail -20 "$T/logs/fio_console.log"
    tmux kill-session -t pwrfio 2>/dev/null
    exit 1
fi
echo "fio: $n processes (12 jobs + fio main)"

tmux new-session -d -s pwrmon "python3 $T/bmc_sampler.py > $T/logs/bmc_sampler_console.log 2>&1"
sleep 3
pgrep -f bmc_sampler >/dev/null || { echo "bmc sampler failed to start"; tail -5 "$T/logs/bmc_sampler_console.log"; exit 1; }
echo "bmc sampler started"

tmux new-session -d -s pwrspec "cd $BASE && ./runspecpower.sh"
sleep 5
tmux ls
echo
echo "watch:  tmux attach -t pwrspec"
echo "power:  tail -f $T/logs/bmc_*.csv"
echo "stop:   bash $T/stop_power_test.sh"
