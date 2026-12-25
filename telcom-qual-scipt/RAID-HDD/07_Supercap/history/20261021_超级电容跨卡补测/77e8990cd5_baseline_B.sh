#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
base=/root/raid10i_supercap_cross_20261021
mkdir -p "$base/baseline" /home/raid10i_supercap_cross_20261021/cardB
set -x
date -Is
ps3cli /call show all > "$base/baseline/controllers.txt"
ps3cli /c1 /vall show all > "$base/baseline/volumes.txt"
ps3cli /c1 /e0 /sall show all > "$base/baseline/drives.txt"
ipmitool sel elist > "$base/baseline/sel.txt"
ps3cli /c1 /e0 /s2 show all | grep -F PPHA391P
ps3cli /c1 /e0 /s2 show
ps3cli /c1 /vall show
ps3cli /c3 /vall show
ps3cli /c1 /fall show || true
ps3cli /c1 /e0 /s2 start locate
