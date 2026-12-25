#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
base=/root/raid10i_supercap_cross_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e65 /s5 show all | grep -F 66JP3XUL
ps3cli /c1 /fall show all | tee "$base/foreign_confirmed.txt"
grep -F SC13_POWERLOSS "$base/foreign_confirmed.txt"
grep -F 'Total Foreign Drive Groups = 1' "$base/foreign_confirmed.txt"
ps3cli /c1 /fall import
ps3cli /c1 /v0 show all
ps3cli /c1 show preservedcache
ps3cli /c1 show events type=latest count=25
date -Is
