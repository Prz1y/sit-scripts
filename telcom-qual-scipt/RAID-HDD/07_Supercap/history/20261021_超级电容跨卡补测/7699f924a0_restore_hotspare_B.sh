#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
base=/root/raid10i_supercap_cross_20261021
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e0 /s2 show all | grep -F PPHA391P
ps3cli /c1 /fall import
ps3cli /c1 /e0 /s2 show | tee "$base/hotspare_after_import.txt"
if grep -E '\|0:2[[:space:]]*\|[0-9]+[[:space:]]*\|UGood[[:space:]]*\|-[[:space:]]*\|' "$base/hotspare_after_import.txt"; then
  ps3cli /c1 /e0 /s2 add hotsparedrive
fi
ps3cli /c1 /e0 /s2 show | tee "$base/hotspare_final.txt"
grep -E '\|0:2[[:space:]]*\|[0-9]+[[:space:]]*\|GHS' "$base/hotspare_final.txt"
ps3cli /c1 /e0 /s2 abort locate
ps3cli /c1 /vall show
ps3cli /c3 /vall show
date -Is
