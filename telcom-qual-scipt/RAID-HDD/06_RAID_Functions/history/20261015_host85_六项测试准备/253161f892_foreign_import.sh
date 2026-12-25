#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_sixcases_20261015
case_dir=$base/15_foreign
exec > >(tee "$case_dir/import_terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run confirmed_foreign ps3cli /c1 /fall show all
grep -Eq 'Total Foreign Drive Groups *= *1$' "$case_dir/confirmed_foreign.txt"
grep -Eq '\|0 +\|0 +\|1.000 GB +\|RAID1 +\|CASE15_18_R1' "$case_dir/confirmed_foreign.txt"
grep -Eq '\|0 +\|0 +\|0 +\|0:0 +\|23 +\|Drive +\|Frgn' "$case_dir/confirmed_foreign.txt"
grep -Eq '\|0 +\|0 +\|1 +\|0:1 +\|24 +\|Drive +\|Frgn' "$case_dir/confirmed_foreign.txt"
run import ps3cli /c1 /fall import
grep -Eq 'Status *= *Success' "$case_dir/import.txt"
run imported_vd ps3cli /c1 /v0 show all
grep -q CASE15_18_R1 "$case_dir/imported_vd.txt"
grep -Eq '\|0/0 +\|RAID1 +\|Optl' "$case_dir/imported_vd.txt"
grep -Eq '\|0:0 +\|23 +\|Online' "$case_dir/imported_vd.txt"
grep -Eq '\|0:1 +\|24 +\|Online' "$case_dir/imported_vd.txt"
run restore_hotspare ps3cli /c1 /e0 /s2 add hotsparedrive
run restore_autoimport ps3cli /c1 set foreignautoimport=on
run stop_locate0 ps3cli /c1 /e0 /s0 abort locate
run stop_locate1 ps3cli /c1 /e0 /s1 abort locate
run final_pds ps3cli /c1 /e0 /sall show
run final_autoimport ps3cli /c1 show foreignautoimport
run imported_events ps3cli /c1 show events type=latest count=20
date -Is > "$case_dir/CAPTURE_COMPLETE"
echo FOREIGN_RAID1_RESTORED_PASS
