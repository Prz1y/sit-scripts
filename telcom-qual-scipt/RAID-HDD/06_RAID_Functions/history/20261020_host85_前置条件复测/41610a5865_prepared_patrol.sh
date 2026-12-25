#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_prereq_20261020
case_dir=$base/prepared_patrol
mkdir -p "$case_dir"
exec > >(tee "$case_dir/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run jbod_origin ps3cli /c1 /e0 /s2 show all
grep -q 'SN *= *PPHA391P' "$case_dir/jbod_origin.txt"
grep -Eq '\|0:2 +\|22 +\|JBOD' "$case_dir/jbod_origin.txt"
run pr_before ps3cli /c1 show patrolread
grep -Eq 'PR Current State *\|Stopped' "$case_dir/pr_before.txt"
run release_jbod ps3cli /c1 /e0 /s2 set good force
run prepare_patrol_eligible_hotspare ps3cli /c1 /e0 /s2 add hotsparedrive
run eligible_target ps3cli /c1 /e0 /s2 show all
grep -Eq '\|0:2 +\|22 +\|GHS' "$case_dir/eligible_target.txt"
run parallel_pr_setup ps3cli /c1 set patrolread maxconcurrentpd=8
run prepared_pr_start ps3cli /c1 start patrolread
seen=0
for i in $(seq 1 12); do
  run "target_progress_$i" ps3cli /c1 /e0 /s2 show patrolread
  run "all_progress_$i" ps3cli /c1 /e0 /sall show patrolread
  if grep -Eq '\|In Progress *\|' "$case_dir/target_progress_$i.txt"; then seen=1; break; fi
  sleep 2
done
run current_pr ps3cli /c1 show patrolread
if ! grep -Eq 'PR Current State *\|Stopped' "$case_dir/current_pr.txt"; then run stop_prepared_pr ps3cli /c1 abort patrolread; fi
run stopped_target ps3cli /c1 /e0 /s2 show patrolread
run remove_temporary_spare ps3cli /c1 /e0 /s2 delete hotsparedrive
run restore_jbod ps3cli /c1 /e0 /s2 set jbod
run restored_jbod ps3cli /c1 /e0 /s2 show all
run restore_parallelism ps3cli /c1 set patrolread maxconcurrentpd=4
run pr_after ps3cli /c1 show patrolread
run prepared_pr_events ps3cli /c1 show events type=latest count=20
[[ $seen == 1 ]] || { echo NO_TARGET_PR_OBSERVED; exit 52; }
grep -q 'Not in Progress' "$case_dir/stopped_target.txt"
grep -Eq '\|0:2 +\|22 +\|JBOD' "$case_dir/restored_jbod.txt"
echo PREPARED_TARGET_PATROL_START_RUN_STOP_RESTORE_VERIFIED
