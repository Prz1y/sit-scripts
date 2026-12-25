#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
ps3cli /c1 /e0 /s2 show all | grep -F PPHA391P
ps3cli /c1 /e0 /s2 set good
ps3cli /c1 /e0 /s2 show
ps3cli /c1 /fall show all || true
ps3cli /c1 /fall import preview || true
date -Is
