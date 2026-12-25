#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e0 /s2 show all
ps3cli /c1 /e0 /s2 show all | grep -F PPHA391P
ps3cli /c1 /e0 /s2 start locate
mkdir -p /home/raid10i_supercap_20261020/cardB
ps3cli /c1 /fall show
ps3cli /c1 /vall show
