#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item10_os_20261020
out=$base/final_verify
mkdir -p "$out"
exec > >(tee "$out/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$out/$label.txt"; printf 'EXIT_CODE=%s\n' "${PIPESTATUS[0]}"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run pds_final ps3cli /c1 /e0 /sall show
run vds_final ps3cli /c1 /vall show all
run ctrl_props_final ps3cli /c1 show all
run pr_final ps3cli /c1 show patrolread
for op in bgi cc init; do run "final_$op" ps3cli /c1 /vall show "$op"; done
run final_erase ps3cli /c1 /e0 /sall show erase
run final_rebuild ps3cli /c1 /e0 /sall show rebuild
run sel_final ipmitool sel elist
run events_final ps3cli /c1 show events type=latest count=25
run excluded_c3_final ps3cli /c3 /vall show all
grep -Eq '\|0/0 *\|RAID1 *\|Optl' "$out/vds_final.txt"
grep -Eaq '\|1/1 *\|RAID0 *\|Optl' "$out/vds_final.txt"
grep -Eq '\|0:2 *\|22 *\|GHS' "$out/pds_final.txt"
for sl in 0 1 3 4 5 6 7; do grep -Eq "\|0:$sl +\|[0-9]+ +\|Online" "$out/pds_final.txt"; done
if grep -q 'In Progress' "$out/final_rebuild.txt"; then echo FAIL_REBUILD_ACTIVE; exit 45; fi
filter(){ grep -E 'SCSI NAA ID|Number of Blocks|Strip Size|Sector Size|^ *\|[0-9]+/[0-9]+|^ *\|0:[0-9]+ ' "$1"; }
filter "$base/baseline/vds.txt" > "$out/vds_reference.txt"
filter "$out/vds_final.txt" > "$out/vds_current.txt"
run vds_unchanged diff -u "$out/vds_reference.txt" "$out/vds_current.txt"
filter "$base/baseline/excluded_c3.txt" > "$out/excluded_reference.txt"
filter "$out/excluded_c3_final.txt" > "$out/excluded_current.txt"
run excluded_unchanged diff -u "$out/excluded_reference.txt" "$out/excluded_current.txt"
run sel_count ipmitool sel info
echo FINAL_VERIFICATION_COMPLETE
