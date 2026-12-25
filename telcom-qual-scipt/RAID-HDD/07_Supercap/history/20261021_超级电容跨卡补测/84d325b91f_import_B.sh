#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
base=/root/raid10i_supercap_cross_20261021
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e0 /s2 show all | grep -F 69HV71RF
ps3cli /c1 /fall show all | tee "$base/foreign_confirmed.txt"
grep -F SC13_POWERLOSS "$base/foreign_confirmed.txt"
grep -F 'Total Foreign Drive Groups = 1' "$base/foreign_confirmed.txt"
ps3cli /c1 /fall import
ps3cli /c1 /v2 show all | tee "$base/imported_vd.txt"
grep -F SC13_POWERLOSS "$base/imported_vd.txt"
grep -F 22a5000155f71d1a "$base/imported_vd.txt"
ps3cli /c1 /vall show
date -Is
