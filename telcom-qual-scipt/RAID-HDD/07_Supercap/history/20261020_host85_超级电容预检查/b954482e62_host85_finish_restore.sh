#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /fall show all | tee /root/raid10i_supercap_20261020/restore_foreign.txt
grep -F I10_RESERVED /root/raid10i_supercap_20261020/restore_foreign.txt
grep -F 'Total Foreign Drive Groups = 1' /root/raid10i_supercap_20261020/restore_foreign.txt
ps3cli /c1 /fall import
ps3cli /c1 /e0 /s3 show | tee /root/raid10i_supercap_20261020/restore_s3.txt
if grep -E '\|0:3[[:space:]]*\|17[[:space:]]*\|Offline' /root/raid10i_supercap_20261020/restore_s3.txt; then
  ps3cli /c1 /e0 /s3 set online force
fi
ps3cli /c1 /e0 /s2 show | tee /root/raid10i_supercap_20261020/restore_s2.txt
if grep -E '\|0:2[[:space:]]*\|22[[:space:]]*\|UGood[[:space:]]*\|-[[:space:]]*\|' /root/raid10i_supercap_20261020/restore_s2.txt; then
  ps3cli /c1 /e0 /s2 add hotsparedrive
fi
ps3cli /c1 /e0 /s2 abort locate
ps3cli /c1 /e0 /sall show
ps3cli /c1 /vall show
ps3cli /c1 /v1 show all
date -Is
