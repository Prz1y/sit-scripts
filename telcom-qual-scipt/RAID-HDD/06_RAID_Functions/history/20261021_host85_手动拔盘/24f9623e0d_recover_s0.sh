#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
for ((i=0;i<30;i++)); do
  if ps3cli /c1 /e0 /s0 show all > "$base/s0/reinserted.txt" 2>&1; then
    if grep -Fq PPH9YBXP "$base/s0/reinserted.txt"; then break; fi
  fi
  sleep 2
done
set -x
date -Is
cat "$base/s0/reinserted.txt"
grep -F PPH9YBXP "$base/s0/reinserted.txt"
ps3cli /c1 /e0 /s1 show all | grep -F PPHA8U6P
ps3cli /c1 /v0 show all | grep -F 2250000155e26db5
if grep -E '\|0:0[[:space:]]*\|[0-9]+[[:space:]]*\|UBad' "$base/s0/reinserted.txt"; then
  ps3cli /c1 /e0 /s0 set good
fi
ps3cli /c1 /e0 /s0 show | tee "$base/s0/reinserted_state.txt"
if grep -E '\|0:0[[:space:]]*\|[0-9]+[[:space:]]*\|UGood' "$base/s0/reinserted_state.txt"; then
  ps3cli /c1 /e0 /s0 insert dg=0 array=0 row=0
fi
ps3cli /c1 /e0 /s0 show | tee "$base/s0/member_restored_state.txt"
if grep -E '\|0:0[[:space:]]*\|[0-9]+[[:space:]]*\|Offline' "$base/s0/member_restored_state.txt"; then
  ps3cli /c1 /e0 /s0 start rebuild
fi
ps3cli /c1 /e0 /s0 show rebuild
ps3cli /c1 /v0 show
ps3cli /c1 show events type=latest count=20 > "$base/s0/events_after_insert.txt"
ipmitool sel elist > "$base/s0/sel_after_insert.txt"
date -Is
