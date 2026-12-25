#!/usr/bin/env bash
# Capture the Lmbench lat_mem_rd local DRAM latency curve on an idle host.
# Usage: run-lmbench-capture.sh <outdir> [sizes...]
# Binds one physical core per NUMA node with local memory allocation and
# saves the full lat_mem_rd curve per node. The hardware-prefetcher BIOS
# state must be arranged and recorded by the operator before running this;
# record that setting with the case evidence afterwards. Read-only outside
# <outdir>. Best local DRAM latency (ns) is derived from the saved curves.
set -u
OUT="${1:?usage: run-lmbench-capture.sh <outdir> [sizes...]}"
shift || true
SIZES="${*:-4m 8m 16m 32m 64m}"
KIT=/root/hygon-avl-610407-004
BUSY="$(ps -e -o comm= | grep -aE '^(stressapptest|memtester|eccmem|fio|lat_mem_rd|mlc|iperf3?|netperf|stress-ng|stress|powercycle|MarginTest|opencc-.+|gcc-multi)$' | tr '\n' ' ')"
[ -z "$BUSY" ] || { echo "OCCUPIED: $BUSY"; exit 1; }
mkdir -p "$OUT" || exit 1
lscpu > "$OUT/lscpu.txt" 2>&1
"$KIT/bin/numactl" --hardware > "$OUT/numactl_hardware.txt" 2>&1
dmidecode -t memory > "$OUT/dmidecode_memory.txt" 2>&1
mapfile -t NODE_CPUS < <(lscpu --online --parse=CPU,CORE,SOCKET,NODE |
  awk -F, '$1 ~ /^[0-9]+$/ && !seen[$4]++ {print $4 ":" $1}')
[ "${#NODE_CPUS[@]}" -gt 0 ] || { echo "no online cores"; exit 1; }
for nc in "${NODE_CPUS[@]}"; do
  node="${nc%%:*}"
  cpu="${nc##*:}"
  taskset -c "$cpu" "$KIT/bin/numactl" --membind="$node" \
    "$KIT/bin/lat_mem_rd" $SIZES > "$OUT/lat_mem_rd_node${node}_cpu${cpu}.txt" 2>&1
  echo "node=$node cpu=$cpu rc=$?"
done
echo "curve_files:"
ls -l "$OUT"/lat_mem_rd_node*.txt || true
echo "capture_done $OUT"
