#!/usr/bin/env bash
# Launch the formal StressAppTest leg in a fresh tmux session.
# Usage: launch-avl-sat.sh <expected_serial>
# Refuses to launch when test processes or an avl tmux session already
# exist, or when the live serial does not match. The runner re-checks
# identity, kernel, DIMM count and occupancy itself before starting.
set -u
SN="${1:?usage: launch-avl-sat.sh <expected_serial>}"
KIT=/root/hygon-avl-610407-004
LIVE="$(cat /sys/class/dmi/id/product_serial)"
echo "live_serial=$LIVE expected_serial=$SN"
[ "$LIVE" = "$SN" ] || { echo "SERIAL_MISMATCH"; exit 1; }
BUSY="$(ps -e -o comm= | grep -aE '^(stressapptest|memtester|eccmem|fio|lat_mem_rd|mlc|iperf3?|netperf|stress-ng|stress|powercycle|MarginTest|opencc-.+|gcc-multi)$' | tr '\n' ' ')"
[ -z "$BUSY" ] || { echo "OCCUPIED: $BUSY"; exit 1; }
tmux has-session -t avl_sat_formal 2>/dev/null && { echo "SESSION_EXISTS avl_sat_formal"; exit 1; }
TS="$(date +%Y%m%d_%H%M%S)"
DIR="$KIT/pressure-results/${TS}_stressapptest_formal"
LOG="$KIT/pressure-results/${TS}_stressapptest_formal_launcher.log"
tmux new-session -d -s avl_sat_formal "bash -c \"cd '$KIT' && . ./env.sh && exec python3 -u '$KIT/run-avl-pressure.py' stressapptest formal '$SN' '$DIR' > '$LOG' 2>&1\""
sleep 5
echo "tmux=$(tmux ls 2>/dev/null | tr '\n' ' ')"
echo "supervisor=$(pgrep -af 'run-avl-pressure.py' | tr '\n' ' ')"
echo "launcher_log:"
tail -n 5 "$LOG" 2>/dev/null | sed 's/^/  /' || echo "  (not yet written)"
if [ -f "$DIR/status.json" ]; then cat "$DIR/status.json"; else echo "status.json not yet written"; fi
exit 0
