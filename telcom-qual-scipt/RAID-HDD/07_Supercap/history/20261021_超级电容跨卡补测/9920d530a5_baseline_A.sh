#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
base=/root/raid10i_supercap_cross_20261021
mkdir -p "$base/baseline" /home/raid10i_supercap_cross_20261021/cardA
set -x
date -Is
ps3cli /call show all > "$base/baseline/controllers.txt"
ps3cli /c1 /vall show all > "$base/baseline/volumes.txt"
ps3cli /c1 /e65 /sall show all > "$base/baseline/drives.txt"
ipmitool sel elist > "$base/baseline/sel.txt"
ps3cli /c1 /e65 /s4 show all | grep -F 69HV71RF
ps3cli /c1 /e65 /s5 show all | grep -F 66JP3XUL
ps3cli /c1 /v0 show all
ps3cli /c1 /v0 show autobgi
ps3cli /c1 show cacheflushint
ps3cli /c1 show preservedcache
ps3cli /c1 /bbu show all
for op in init bgi cc; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 /e65 /sall show rebuild
ps3cli /c1 show patrolread
