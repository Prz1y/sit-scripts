#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /sall show | tee /root/raid10i_supercap_cross_20261021/after_pull_drives.txt
if grep -E '\|65:(4|5)[[:space:]]*\|' /root/raid10i_supercap_cross_20261021/after_pull_drives.txt; then echo STOP_EXPECTED_MEMBERS_STILL_PRESENT; exit 43; fi
ps3cli /c1 show preservedcache
ps3cli /c1 /bbu show status
ps3cli /c1 show events type=latest count=20
date -Is
