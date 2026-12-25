#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e0 /sall show | tee /root/raid10i_supercap_cross_20261021/receiver_before.txt
if grep -E '\|0:2[[:space:]]*\|' /root/raid10i_supercap_cross_20261021/receiver_before.txt; then echo RECEIVER_NOT_EMPTY; exit 43; fi
echo RECEIVER_SLOT_0_2_EMPTY
