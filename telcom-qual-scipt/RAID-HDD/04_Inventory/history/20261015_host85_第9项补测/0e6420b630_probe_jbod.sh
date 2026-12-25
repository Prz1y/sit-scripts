#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_gap_20261015
case_dir=$base/jbod
if [[ ${1:-} != worker ]]; then
  [[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
  tmux new-session -d -s raid10i_gap_jbod_20261015 "bash $base/probe_jbod.sh worker"
  tmux list-panes -t raid10i_gap_jbod_20261015 -F '#{pane_pid} #{pane_current_command}'
  exit
fi
exec > "$case_dir/probe_worker.txt" 2>&1
trap 'printf "%s\n" "$?" > "$case_dir/probe_exit.txt"' EXIT
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; set -e; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
ps3cli /c1 /e0 /s2 show all > "$case_dir/guard_jbod.txt"
grep -q 'SN *= *PPHA391P' "$case_dir/guard_jbod.txt"
grep -Eq '\|0:2 +\|22 +\|JBOD' "$case_dir/guard_jbod.txt"
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]'; then echo STOP_TEST_DISK_MOUNTED; exit 43; fi
if run direct_jbod_erase ps3cli /c1 /e0 /s2 start erase simple; then
  sleep 3
  run direct_jbod_erase_progress ps3cli /c1 /e0 /s2 show erase
  run direct_jbod_erase_abort ps3cli /c1 /e0 /s2 abort erase
  run direct_jbod_erase_stopped ps3cli /c1 /e0 /s2 show erase
fi
run jbod_after_erase_attempt ps3cli /c1 /e0 /s2 show
run original_pr ps3cli /c1 show patrolread
run parallel_pr_setting ps3cli /c1 set patrolread maxconcurrentpd=8
run pr_vd_mapping ps3cli /c1 /v0 show all
run start_pr ps3cli /c1 start patrolread
for i in $(seq 1 12); do
  run "all_disks_$i" ps3cli /c1 /e0 /sall show patrolread
  run "jbod_state_$i" ps3cli /c1 /e0 /s2 show
  run "controller_$i" ps3cli /c1 show patrolread
  if grep -Eq 'PR Current State *\|Stopped' "$case_dir/controller_$i.txt"; then break; fi
  sleep 3
done
if ! grep -Eq 'PR Current State *\|Stopped' "$case_dir/controller_$i.txt"; then run stop_pr ps3cli /c1 stop patrolread; fi
run restore_pr_concurrency ps3cli /c1 set patrolread maxconcurrentpd=4
run final_pr ps3cli /c1 show patrolread
run native_events ps3cli /c1 show events type=latest count=25
run sel_after_probe ipmitool sel elist
echo JBOD_PROBE_CAPTURE_COMPLETE
