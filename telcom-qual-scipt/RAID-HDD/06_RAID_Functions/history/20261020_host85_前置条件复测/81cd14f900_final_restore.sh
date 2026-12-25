#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_prereq_20261020
case_dir=$base/final_restore
mkdir -p "$case_dir"
exec > >(tee "$case_dir/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run target_before ps3cli /c1 /e0 /s2 show all
grep -q 'SN *= *PPHA391P' "$case_dir/target_before.txt"
grep -Eq '\|0:2 +\|22 +\|JBOD' "$case_dir/target_before.txt"
run restore_ugood ps3cli /c1 /e0 /s2 set good force
run restore_original_hotspare ps3cli /c1 /e0 /s2 add hotsparedrive
run final_pds ps3cli /c1 /e0 /sall show
grep -Eq '\|0:2 +\|22 +\|GHS' "$case_dir/final_pds.txt"
run final_vds ps3cli /c1 /vall show all
run final_pr ps3cli /c1 show patrolread
run final_uncfg ps3cli /c1 show prcorrectunconfiguredareas
grep -Eq 'PR Mode *\|Auto' "$case_dir/final_pr.txt"
grep -Eq 'PR MaxConcurrentPd *\|4' "$case_dir/final_pr.txt"
grep -Eq 'PR Current State *\|Stopped' "$case_dir/final_pr.txt"
for op in init bgi cc; do run "final_$op" ps3cli /c1 /vall show "$op"; done
run final_erase ps3cli /c1 /e0 /sall show erase
run final_rebuild ps3cli /c1 /e0 /sall show rebuild
run final_blocks lsblk -S -o NAME,HCTL,TYPE,VENDOR,MODEL,SERIAL,WWN
run final_sel ipmitool sel elist
run final_events ps3cli /c1 show events type=latest count=20
ps3cli /c3 /vall show all > "$case_dir/excluded_18i.txt"
filter(){ grep -E 'SCSI NAA ID|Number of Blocks|Strip Size|Sector Size|^ *\|[0-9]+/[0-9]+|^ *\|0:[0-9]+ ' "$1"; }
filter "$base/baseline/vds.txt" > "$case_dir/vds_reference.txt"
filter "$case_dir/final_vds.txt" > "$case_dir/vds_current.txt"
run original_vds_unchanged diff -u "$case_dir/vds_reference.txt" "$case_dir/vds_current.txt"
filter "$base/baseline/excluded_18i.txt" > "$case_dir/excluded_reference.txt"
filter "$case_dir/excluded_18i.txt" > "$case_dir/excluded_current.txt"
run excluded_vds_unchanged diff -u "$case_dir/excluded_reference.txt" "$case_dir/excluded_current.txt"
echo FINAL_RESTORATION_VERIFIED
