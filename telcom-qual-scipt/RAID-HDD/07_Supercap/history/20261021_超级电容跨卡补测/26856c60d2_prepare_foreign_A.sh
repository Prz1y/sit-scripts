#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
for ((i=0;i<18;i++)); do
  if ps3cli /c1 /e65 /s5 show all > /root/raid10i_supercap_cross_20261021/recovery_member_probe.txt 2>&1; then
    if grep -Fq 66JP3XUL /root/raid10i_supercap_cross_20261021/recovery_member_probe.txt; then break; fi
  fi
  sleep 5
done
ps3cli /c1 /e65 /s5 show all | tee /root/raid10i_supercap_cross_20261021/recovery_member.txt
grep -F 66JP3XUL /root/raid10i_supercap_cross_20261021/recovery_member.txt
ps3cli /c1 /e65 /sall show | tee /root/raid10i_supercap_cross_20261021/recovery_drives.txt
if grep -E '\|65:4[[:space:]]*\|' /root/raid10i_supercap_cross_20261021/recovery_drives.txt; then echo STOP_OTHER_MEMBER_PRESENT; exit 43; fi
ps3cli /c1 /e65 /s5 set good
ps3cli /c1 /fall show all
ps3cli /c1 /fall import preview
ps3cli /c1 show preservedcache
