#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_prereq_20261020
case_dir=$base/patrol_prerequisites
mkdir -p "$case_dir"
exec > >(tee "$case_dir/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; set -e; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run baseline_pr ps3cli /c1 show patrolread
run baseline_uncfg ps3cli /c1 show prcorrectunconfiguredareas
grep -q '|PRCorrectUnconfiguredAreas |On' "$case_dir/baseline_uncfg.txt"
run target_before ps3cli /c1 /e0 /s2 show all
grep -q 'SN *= *PPHA391P' "$case_dir/target_before.txt"
grep -Eq '\|0:2 +\|22 +\|JBOD' "$case_dir/target_before.txt"
run repair_help ps3cli /c1 /e0 /s2 start repair help
run manual_pr_setup ps3cli /c1 set patrolread mode=manual maxconcurrentpd=8 uncfgareas=on
run manual_jbod_pr_start ps3cli /c1 start patrolread
for i in $(seq 1 6); do
  run "jbod_pr_$i" ps3cli /c1 /e0 /s2 show patrolread
  run "all_pr_$i" ps3cli /c1 /e0 /sall show patrolread
  run "controller_$i" ps3cli /c1 show patrolread
  if grep -Eq 'PR Current State *\|Stopped' "$case_dir/controller_$i.txt"; then break; fi
  sleep 3
done
if ! grep -Eq 'PR Current State *\|Stopped' "$case_dir/controller_$i.txt"; then run stop_jbod_trial ps3cli /c1 abort patrolread; fi
run prepare_unconfigured ps3cli /c1 /e0 /s2 set good force
run unconfigured_pr_start ps3cli /c1 start patrolread
for i in $(seq 1 5); do
  run "ugood_pr_$i" ps3cli /c1 /e0 /s2 show patrolread
  run "ugood_controller_$i" ps3cli /c1 show patrolread
  if grep -Eq '\|In Progress *\|' "$case_dir/ugood_pr_$i.txt"; then break; fi
  if grep -Eq 'PR Current State *\|Stopped' "$case_dir/ugood_controller_$i.txt"; then break; fi
  sleep 3
done
if ! grep -Eq 'PR Current State *\|Stopped' "$case_dir/ugood_controller_$i.txt"; then run stop_unconfigured_trial ps3cli /c1 abort patrolread; fi
run return_jbod ps3cli /c1 /e0 /s2 set jbod
run restore_pr_settings ps3cli /c1 set patrolread mode=auto maxconcurrentpd=4 uncfgareas=on
run final_pr ps3cli /c1 show patrolread
run final_target ps3cli /c1 /e0 /s2 show all
run pr_events ps3cli /c1 show events type=latest count=20
echo PR_PREREQUISITES_CAPTURED
