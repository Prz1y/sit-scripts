#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_sixcases_20261015
if [[ ${1:-} != worker ]]; then
  [[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
  tmux new-session -d -s raid10i_cc_pr_ready_20261015 "bash $base/cc_patrol.sh worker"
  tmux list-panes -t raid10i_cc_pr_ready_20261015 -F '#{pane_pid} #{pane_current_command}'
  exit
fi
mkdir -p "$base/17_cc_success" "$base/16_patrol" "$base/cc_prerequisite"
exec > "$base/cc_patrol_ready_worker.txt" 2>&1
trap 'rc=$?; printf "%s\n" "$rc" > "$base/ready_worker_exit.txt"' EXIT
run(){ local label=$1; shift; { printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; set -e; printf 'EXIT_CODE=%s\n' "$rc"; [[ $rc == 0 ]] || return "$rc"; } | tee -a "$case_dir/terminal.txt"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
case_dir=$base/cc_prerequisite
run fixture ps3cli /c1 /v0 show all
grep -q CASE15_18_R1 "$case_dir/fixture.txt"
run start_full_init ps3cli /c1 /v0 start init full
for i in $(seq 1 120); do
  run "init_$i" ps3cli /c1 /v0 show init
  if grep -q 'Not in Progress' "$case_dir/init_$i.txt"; then break; fi
  sleep 3
done
grep -q 'Not in Progress' "$case_dir/init_$i.txt" || exit 50
case_dir=$base/17_cc_success
run baseline_events ps3cli /c1 show events type=latest count=20
run fixture ps3cli /c1 /v0 show all
grep -q CASE15_18_R1 "$case_dir/fixture.txt"
run start_cc ps3cli /c1 /v0 start cc
grep -Eq 'Status *= *Success' "$case_dir/start_cc.txt"
for i in $(seq 1 120); do
  run "progress_$i" ps3cli /c1 /v0 show cc
  if grep -q 'Not in Progress' "$case_dir/progress_$i.txt"; then break; fi
  sleep 3
done
grep -q 'Not in Progress' "$case_dir/progress_$i.txt" || exit 51
run completed_events ps3cli /c1 show events type=latest count=30
run final_vd ps3cli /c1 /v0 show all
date -Is > "$case_dir/CAPTURE_COMPLETE"
case_dir=$base/16_patrol
run baseline ps3cli /c1 show patrolread
run baseline_events ps3cli /c1 show events type=latest count=20
run start_patrol ps3cli /c1 start patrolread
grep -Eq 'Status *= *Success' "$case_dir/start_patrol.txt"
for i in $(seq 1 120); do
  run "controller_$i" ps3cli /c1 show patrolread
  run "disks_$i" ps3cli /c1 /e0 /sall show patrolread
  if grep -Eq 'PR Current State *\|Stopped' "$case_dir/controller_$i.txt"; then break; fi
  sleep 3
done
run completed_events ps3cli /c1 show events type=latest count=40
date -Is > "$case_dir/CAPTURE_COMPLETE"
