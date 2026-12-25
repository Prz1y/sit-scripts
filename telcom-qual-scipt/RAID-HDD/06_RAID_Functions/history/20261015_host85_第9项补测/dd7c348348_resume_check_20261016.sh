#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
date -Is
printf '\nACTIVE_TEST_CHECK\n'
if ps -eo pid,comm | awk '$2 ~ /^(fio|badblocks|stressapptest|memtester|ps3cli)$/ {print; found=1} END {exit !found}'; then
  echo STOP_ACTIVE_WORKLOAD
  exit 42
fi
printf '\nTMUX\n'
tmux ls || true
printf '\nMOUNTS\n'
findmnt -rn -o SOURCE,TARGET
printf '\nSLOT2\n'
ps3cli /c1 /e0 /s2 show all
printf '\nVDS\n'
ps3cli /c1 /vall show all
printf '\nCURRENT_OPERATIONS\n'
for op in init cc bgi; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 /e0 /sall show erase
ps3cli /c1 /e0 /sall show rebuild
ps3cli /c1 show patrolread
printf '\nSEL\n'
ipmitool sel elist
