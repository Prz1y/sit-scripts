#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_gap_20261015
case_dir=$base/restoration_20261016
mkdir -p "$case_dir"
exec > >(tee "$case_dir/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
if ps -eo comm= | awk '/^(fio|badblocks|memtester|stressapptest|ps3cli)$/ {found=1} END{exit !found}'; then echo STOP_ACTIVE_WORKLOAD; exit 42; fi
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]'; then echo STOP_MOUNTED_TEST_DISK; exit 43; fi
run target_before ps3cli /c1 /e0 /s2 show all
grep -q 'SN *= *PPHA391P' "$case_dir/target_before.txt"
grep -Eq '\|0:2 +\|22 +\|JBOD' "$case_dir/target_before.txt"
run restore_ugood ps3cli /c1 /e0 /s2 set good force
run confirm_ugood ps3cli /c1 /e0 /s2 show
grep -Eq '\|0:2 +\|22 +\|UGood' "$case_dir/confirm_ugood.txt"
run restore_global_hotspare ps3cli /c1 /e0 /s2 add hotsparedrive
run final_pds ps3cli /c1 /e0 /sall show
grep -Eq '\|0:2 +\|22 +\|GHS' "$case_dir/final_pds.txt"
run final_vds ps3cli /c1 /vall show all
run final_pr ps3cli /c1 show patrolread
grep -Eq 'PR MaxConcurrentPd *\|4' "$case_dir/final_pr.txt"
grep -Eq 'PR Current State *\|Stopped' "$case_dir/final_pr.txt"
for op in init cc bgi; do run "final_$op" ps3cli /c1 /vall show "$op"; done
run final_erase ps3cli /c1 /e0 /sall show erase
run final_rebuild ps3cli /c1 /e0 /sall show rebuild
run final_sel ipmitool sel elist
run final_events ps3cli /c1 show events type=latest count=20
ps3cli /c3 /vall show all > "$case_dir/excluded_18i.txt"
filter(){ grep -E 'SCSI NAA ID|Number of Blocks|Strip Size|Sector Size|^ *\|[0-9]+/[0-9]+|^ *\|0:[0-9]+ ' "$1"; }
filter "$base/baseline/vds.txt" > "$case_dir/vds_reference.txt"
filter "$case_dir/final_vds.txt" > "$case_dir/vds_current.txt"
run compare_test_vds diff -u "$case_dir/vds_reference.txt" "$case_dir/vds_current.txt"
filter "$base/baseline/excluded_18i.txt" > "$case_dir/excluded_reference.txt"
filter "$case_dir/excluded_18i.txt" > "$case_dir/excluded_current.txt"
run compare_excluded_vds diff -u "$case_dir/excluded_reference.txt" "$case_dir/excluded_current.txt"
echo RESTORATION_VERIFIED
