#!/bin/bash
set -uo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
ps3cli /c1 /e0 /s0 set good help
ps3cli /c1 /fall import help
ps3cli /c1 show events type=latest count=15
