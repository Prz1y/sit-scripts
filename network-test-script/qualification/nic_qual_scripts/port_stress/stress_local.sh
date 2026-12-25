#!/bin/bash
#=======================================================================
# stress_local.sh - kick off / query / stop the 48h NIC stress test
# (stress_net48.sh) from the local machine.
#
# IMPORTANT: run this script INSIDE WSL. The Windows-side sshpass
# misjudges passwords; WSL's sshpass (/usr/bin/sshpass 1.10) works.
#
# Usage (inside WSL, from the directory containing both scripts):
#   ./stress_local.sh start    # push scripts, start servers on 169 + clients on 71
#   ./stress_local.sh status   # status on both servers
#   ./stress_local.sh report   # final PASS/FAIL report from 71
#   ./stress_local.sh fetch    # pull report + iperf logs into ./stress_results/
#   ./stress_local.sh stop     # stop test on both servers
#=======================================================================
set -u

SRV71="${SRV_CLIENT:-192.168.1.10}"
SRV169="${SRV_PEER:-192.168.1.20}"
USER=root
: "${SSHPASS:?Set SSHPASS env var}"
SCRIPT=stress_net48.sh
export SSHPASS

rssh() { # $1=host, rest=remote command
    local host=$1
    shift
    sshpass -e ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 "$USER@$host" "$*"
}

push() {
    sshpass -e scp -o StrictHostKeyChecking=no "$SCRIPT" "$USER@$1:/root/$SCRIPT"
}

case "${1:-}" in
    start)
        echo "== push $SCRIPT to both servers =="
        push "$SRV71" || { echo "push to 71 failed"; exit 1; }
        push "$SRV169" || { echo "push to 169 failed"; exit 1; }
        echo "== start iperf servers on 169 =="
        rssh "$SRV169" "bash /root/$SCRIPT stop >/dev/null 2>&1; bash /root/$SCRIPT server"
        sleep 3
        echo "== start iperf clients on 71 =="
        rssh "$SRV71" "bash /root/$SCRIPT stop >/dev/null 2>&1; bash /root/$SCRIPT client"
        echo "== done =="
        ;;
    status)
        echo "----- 71 (client) -----"
        rssh "$SRV71" "bash /root/$SCRIPT status"
        echo ""
        echo "----- 169 (server) ----"
        rssh "$SRV169" "bash /root/$SCRIPT status"
        ;;
    report)
        rssh "$SRV71" "bash /root/$SCRIPT report"
        ;;
    fetch)
        # remote logdir is /root/stress_net48 (LOGDIR in stress_net48.sh)
        RDIR=/root/stress_net48
        mkdir -p stress_results
        sshpass -e scp -o StrictHostKeyChecking=no "$USER@$SRV71:$RDIR/report_*.txt" stress_results/ 2>/dev/null
        sshpass -e scp -o StrictHostKeyChecking=no "$USER@$SRV71:$RDIR/iperf/*.log" stress_results/ 2>/dev/null
        sshpass -e scp -o StrictHostKeyChecking=no "$USER@$SRV71:$RDIR/check/check.log" stress_results/ 2>/dev/null
        echo "pulling sar_dev.log (case-required bandwidth log, may be ~100MB) ..."
        sshpass -e scp -o StrictHostKeyChecking=no "$USER@$SRV71:$RDIR/sar/sar_dev.log" stress_results/ 2>/dev/null
        echo "results copied to ./stress_results/"
        ls -la stress_results/
        ;;
    stop)
        rssh "$SRV71" "bash /root/$SCRIPT stop"
        rssh "$SRV169" "bash /root/$SCRIPT stop"
        ;;
    *)
        echo "usage: $0 {start|status|report|fetch|stop}   (run inside WSL)"
        ;;
esac
