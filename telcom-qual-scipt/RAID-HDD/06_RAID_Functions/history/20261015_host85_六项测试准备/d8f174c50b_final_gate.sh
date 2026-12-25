#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_sixcases_20261015
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run(){ printf '\n[%s] COMMAND=' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@"; printf 'EXIT_CODE=0\n'; }
run ps3cli /c1 /vall show
run ps3cli /c1 /e0 /sall show
for op in init bgi cc; do run ps3cli /c1 /vall show "$op"; done
run ps3cli /c1 show patrolread
run ps3cli /c1 show foreignautoimport
ps3cli /c3 /vall show all > "$base/excluded_18i_final.txt"
filter(){ grep -E 'SCSI NAA ID|Number of Blocks|Strip Size|Sector Size|^ *\|[0-9]+/[0-9]+|^ *\|0:[0-9]+ ' "$1"; }
filter "$base/baseline/excluded_18i_vds.txt" > "$base/excluded_reference.txt"
filter "$base/excluded_18i_final.txt" > "$base/excluded_current.txt"
run diff -u "$base/excluded_reference.txt" "$base/excluded_current.txt"
echo EXCLUDED_18I_CONFIGURATION_UNCHANGED
