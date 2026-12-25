#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
for ((i=1;i<=15;i++)); do
  date -Is
  printf 'RECEIVER_PROBE=%s\n' "$i"
  if ps3cli /c1 /e0 /s2 show all > "$base/received_member.txt" 2>&1; then
    if grep -Fq 'SN                   =' "$base/received_member.txt"; then break; fi
  fi
  sleep 5
done
cat "$base/received_member.txt"
grep -F 'SN                   = 69HV71RF' "$base/received_member.txt"
set -x
if grep -E '\|0:2[[:space:]]*\|[0-9]+[[:space:]]*\|UBad' "$base/received_member.txt"; then
  ps3cli /c1 /e0 /s2 set good
fi
ps3cli /c1 /fall show all | tee "$base/foreign_preview.txt"
grep -F SC13_POWERLOSS "$base/foreign_preview.txt"
grep -F 'Total Foreign Drive Groups = 1' "$base/foreign_preview.txt"
ps3cli /c1 /fall import preview
date -Is
