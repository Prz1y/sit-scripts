#!/bin/bash
# quick6.sh - 6-port (ens4/5/6) TCP one-way test, 30s, classic iperf -w 512k
# Run on 71 (client). Requires classic iperf server on 169 port 5001.
set -u

DUR=30
PORT=5001
DEST=.169
SRC=.71
OUT=/root/quick6
mkdir -p "$OUT"
: > "$OUT/results.txt"

echo "== starting 6 iperf clients, ${DUR}s each =="
declare -A pids
for subnet in 40 41 50 51 60 61; do
    iface=""
    case $subnet in
        40) iface=ens4f0;; 41) iface=ens4f1;;
        50) iface=ens5f0;; 51) iface=ens5f1;;
        60) iface=ens6f0;; 61) iface=ens6f1;;
    esac
    iperf -c "192.168.${subnet}${DEST}" -B "192.168.${subnet}${SRC}" \
          -w 512k -i 2 -t "$DUR" -p "$PORT" > "$OUT/${iface}.log" 2>&1 &
    pids[$iface]=$!
done

for iface in "${!pids[@]}"; do
    wait "${pids[$iface]}"
done

echo "== results =="
printf "%-9s %-14s %s\n" "port" "bandwidth" "status"
for iface in ens4f0 ens4f1 ens5f0 ens5f1 ens6f0 ens6f1; do
    line=$(grep 'bits/sec' "$OUT/${iface}.log" 2>/dev/null | tail -1)
    bw=$(echo "$line" | grep -oE '[0-9.]+ [GMK]bits/sec' | tail -1)
    if [ -z "$bw" ]; then
        res="FAIL_NO_DATA"
        bw="-"
    else
        g=$(echo "$bw" | awk '{print $1}')
        u=$(echo "$bw" | awk '{print $2}')
        case "$u" in
            G*) gv=$g;;
            M*) gv=$(awk -v v=$g 'BEGIN{printf "%.3f", v/1000}');;
            *)  gv=0;;
        esac
        if awk "BEGIN{exit !($gv >= 9.0)}"; then res="PASS"; else res="FAIL(${gv}G)"; fi
    fi
    printf "%-9s %-14s %s\n" "$iface" "$bw" "$res"
    echo "$iface $bw $res" >> "$OUT/results.txt"
done
echo "== done, logs in $OUT =="
