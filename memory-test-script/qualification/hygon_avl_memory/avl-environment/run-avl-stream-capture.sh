#!/usr/bin/env bash
# Capture STREAM Copy case evidence on an idle host (kit run-avl-stream).
# Usage: run-avl-stream-capture.sh <outdir> [repeats]
# Saves placement, topology and memory configuration evidence, then runs
# run-avl-stream (All Cores, local memory) repeatedly and saves each full
# output. Reports every Copy line found. Read-only outside <outdir>.
# Best-Copy selection and efficiency are computed from the saved outputs;
# the verdict also needs the Hygon-confirmed 7447N/DIMM limit.
set -u
OUT="${1:?usage: run-avl-stream-capture.sh <outdir> [repeats]}"
REPEATS="${2:-5}"
KIT=/root/hygon-avl-610407-004
BUSY="$(ps -e -o comm= | grep -aE '^(stressapptest|memtester|eccmem|fio|lat_mem_rd|mlc|iperf3?|netperf|stress-ng|stress|powercycle|MarginTest|opencc-.+|gcc-multi)$' | tr '\n' ' ')"
[ -z "$BUSY" ] || { echo "OCCUPIED: $BUSY"; exit 1; }
mkdir -p "$OUT" || exit 1
"$KIT/bin/run-avl-stream" --show-placement > "$OUT/placement.txt" 2>&1
"$KIT/bin/numactl" --hardware > "$OUT/numactl_hardware.txt" 2>&1
lscpu > "$OUT/lscpu.txt" 2>&1
dmidecode -t 17 > "$OUT/dmidecode_type17.txt" 2>&1
dmidecode -t memory > "$OUT/dmidecode_memory.txt" 2>&1
grep -aE 'Configured Memory Speed|Speed:|Locator:' "$OUT/dmidecode_memory.txt" > "$OUT/memory_speed_summary.txt" || true
free -m > "$OUT/free_m.txt" 2>&1
for i in $(seq 1 "$REPEATS"); do
  if "$KIT/bin/run-avl-stream" > "$OUT/stream_run_$(printf '%02d' "$i").txt" 2>&1; then
    echo "run_$i rc=0"
  else
    echo "run_$i rc=$?"
  fi
done
echo "copy_lines:"
grep -aH -E 'Copy' "$OUT"/stream_run_*.txt || echo "  (no Copy lines parsed yet)"
echo "capture_done $OUT"
exit 0
