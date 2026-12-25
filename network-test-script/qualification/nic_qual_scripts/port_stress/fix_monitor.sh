#!/bin/bash
# fix_monitor.sh - restart stress_net48 monitor with fixed logic and reset check.log
# Run as root on each server.
set -u
LOGDIR=/root/stress_net48

echo "== kill all stress monitors =="
pkill -9 -f '[s]tress_net48.sh monitor' 2>/dev/null
sleep 2
left=$(ps -ef | grep '[s]tress_net48.sh monitor' | grep -v grep | wc -l)
echo "monitor procs left: ${left}"

echo "== reset check.log (drop early false-ALERT snapshots) =="
if [ -f "${LOGDIR}/check/check.log" ]; then
    mv "${LOGDIR}/check/check.log" "${LOGDIR}/check/check.log.bak.$(date +%H%M%S)"
    echo "old check.log archived"
fi
: > "${LOGDIR}/check/check.log"

echo "== restart single monitor with fixed script =="
nohup bash /root/stress_net48.sh monitor >> "${LOGDIR}/check/monitor.log" 2>&1 &
sleep 3
ps -ef | grep '[s]tress_net48.sh monitor' | grep -v grep
echo "DONE"
