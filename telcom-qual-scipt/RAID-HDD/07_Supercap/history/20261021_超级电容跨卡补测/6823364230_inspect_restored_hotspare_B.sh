#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
for ((i=0;i<18;i++)); do
  if ps3cli /c1 /e0 /s2 show all > "$base/returned_B_hotspare.txt" 2>&1; then
    if grep -Fq PPHA391P "$base/returned_B_hotspare.txt"; then break; fi
  fi
  sleep 5
done
set -x
cat "$base/returned_B_hotspare.txt"
grep -F PPHA391P "$base/returned_B_hotspare.txt"
ps3cli /c1 /vall show
ps3cli /c1 /fall show all || true
ps3cli /c1 /e0 /s2 abort locate
date -Is
