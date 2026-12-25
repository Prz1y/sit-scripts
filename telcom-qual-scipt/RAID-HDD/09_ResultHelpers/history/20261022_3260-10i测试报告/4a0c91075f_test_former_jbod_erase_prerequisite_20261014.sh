#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_jbod_prerequisite_20261014
mkdir -p "$base/work"
exec > >(tee "$base/terminal_raw.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]';then exit 4;fi
ps3cli /c1 /e65 /s7 show all > "$base/before.txt"
grep -q '69HYP15E' "$base/before.txt"
grep -Eq '\|65:7 *\|26 *\|UGood *\|' "$base/before.txt"
run() { local label=$1;shift;printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n';ps3cli "$@" | tee "$base/work/$label.txt";grep -Eq 'Status *= *Success' "$base/work/$label.txt"; }
run set_jbod /c1 /e65 /s7 set jbod
run jbod_readback /c1 /e65 /s7 show all
grep -Eq '\|65:7 *\|26 *\|JBOD *\|' "$base/work/jbod_readback.txt"
run prepare_ugood /c1 /e65 /s7 set good force
run ugood_readback /c1 /e65 /s7 show all
grep -Eq '\|65:7 *\|26 *\|UGood *\|' "$base/work/ugood_readback.txt"
run start_erase /c1 /e65 /s7 start erase simple
sleep 10
run running_erase /c1 /e65 /s7 show erase
grep -q '|In Progress' "$base/work/running_erase.txt"
run abort_short_erase /c1 /e65 /s7 abort erase
sleep 3
run stopped_erase /c1 /e65 /s7 show erase
grep -q 'Not in Progress' "$base/work/stopped_erase.txt"
run return_jbod /c1 /e65 /s7 set jbod
run final_jbod_readback /c1 /e65 /s7 show all
run restore_slot7_ug_for_pending_raid1 /c1 /e65 /s7 set good force
run final_ugood /c1 /e65 /s7 show all
ipmitool sel elist > "$base/sel_after.txt"
echo 'FORMER_JBOD_ERASE_WITH_UGOOD_PRECONDITION=PASS'