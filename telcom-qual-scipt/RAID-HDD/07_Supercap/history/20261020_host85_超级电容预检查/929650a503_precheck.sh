#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_20261020
mkdir -p "$base/baseline"
exec > >(tee "$base/baseline/precheck.txt") 2>&1
serial=$(dmidecode -s system-serial-number)
printf 'SYSTEM_SERIAL=%s\n' "$serial"
[[ "$serial" == 202511261 ]] || exit 41
date -Is
if ps -eo pid,comm | awk '$2 ~ /^(fio|dd|badblocks|memtester|stressapptest|ps3cli)$/ {print;found=1} END{exit !found}'; then echo STOP_ACTIVE_WORKLOAD; exit 42; fi
tmux ls || true
findmnt -rn -o SOURCE,TARGET
df -B1 /root /home
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
ps3cli /call show all | tee "$base/baseline/all_controllers.txt"
ps3cli /c1 /vall show all > "$base/baseline/card_a_vds.txt"
ps3cli /c1 /eall /sall show all > "$base/baseline/card_a_pds.txt"
ps3cli /c3 /vall show all > "$base/baseline/card_b_candidate_vds.txt"
ps3cli /c3 /eall /sall show all > "$base/baseline/card_b_candidate_pds.txt"
for card in 1 3; do
  for op in init bgi cc; do ps3cli /c"$card" /vall show "$op"; done
  ps3cli /c"$card" /eall /sall show erase
  ps3cli /c"$card" /eall /sall show rebuild
  ps3cli /c"$card" show patrolread
done
ps3cli /c1 show cacheflushint
ps3cli /c1 show autobgi
ps3cli /c1 /bbu show all
ipmitool sel elist > "$base/baseline/sel.txt"
