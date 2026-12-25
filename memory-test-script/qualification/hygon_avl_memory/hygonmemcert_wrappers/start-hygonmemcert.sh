#!/usr/bin/env bash
# Launch the vendor HygonMemCert auto run in a persistent tmux session.
# Usage: start-hygonmemcert.sh            (run from the host; root)
# Precondition: license saved (./HygonMemCert license save -i <string>) and
# config.ini/hconfig.ini values confirmed with the operator.
# The suite reboots the host during PowerCycle; the tool resumes itself
# after reboot. The console log keeps the launcher output.
set -u
export LC_ALL=C
D=/root/HygonMemCert-V0.1.7
cd "$D" || exit 1
if tmux has-session -t hygonmemcert 2>/dev/null; then
  echo "SESSION_EXISTS hygonmemcert"
  exit 1
fi
tmux new-session -d -s hygonmemcert "bash -c 'cd $D && LC_ALL=C ./HygonMemCert auto >> $D/auto_console.log 2>&1'"
sleep 3
echo "tmux=$(tmux ls 2>/dev/null | tr '\n' ' ')"
echo "launcher_log_tail:"
tail -n 6 "$D/auto_console.log" 2>/dev/null | sed 's/^/  /'
echo "STARTED"
exit 0
