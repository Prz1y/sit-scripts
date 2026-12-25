#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
base=/root/raid10i_supercap_cross_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
[[ $(cat "$base/recovery/process_exit.txt") == 0 ]]
if pgrep -x fio; then exit 42; fi
for ((i=0;i<18;i++)); do
  if ps3cli /c1 /e65 /s4 show all > "$base/returned_A_member.txt" 2>&1; then
    if grep -Fq 69HV71RF "$base/returned_A_member.txt"; then break; fi
  fi
  sleep 5
done
cat "$base/returned_A_member.txt"
grep -F 69HV71RF "$base/returned_A_member.txt"
ps3cli /c1 /e65 /s5 show all | grep -F 66JP3XUL
ps3cli /c1 /v0 show all | grep -F 22a5000155f71d1a
if grep -E '\|65:4[[:space:]]*\|[0-9]+[[:space:]]*\|UBad' "$base/returned_A_member.txt"; then
  ps3cli /c1 /e65 /s4 set good
fi
ps3cli /c1 /e65 /s4 show | tee "$base/returned_A_state.txt"
if grep -E '\|65:4[[:space:]]*\|[0-9]+[[:space:]]*\|UGood' "$base/returned_A_state.txt"; then
  ps3cli /c1 /e65 /s4 insert dg=0 array=0 row=0
fi
ps3cli /c1 /e65 /s4 show | tee "$base/returned_A_inserted.txt"
if grep -E '\|65:4[[:space:]]*\|[0-9]+[[:space:]]*\|Offline' "$base/returned_A_inserted.txt"; then
  ps3cli /c1 /e65 /s4 start rebuild
fi
ps3cli /c1 /e65 /s4 show rebuild
ps3cli /c1 /v0 show
ps3cli /c1 /e65 /s4 abort locate
ps3cli /c1 /e65 /s5 abort locate
ps3cli /c1 show cacheflushint
date -Is
