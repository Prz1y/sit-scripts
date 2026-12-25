#!/bin/bash
set -Euo pipefail
export LC_ALL=C
base=/root/raid10i_sixcases_20261015
case_dir=$base/20_logs
if [[ ${1:-} != worker ]]; then
  [[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
  tmux new-session -d -s raid10i_logs_20261015 "bash $base/collect_logs.sh worker"
  tmux list-panes -t raid10i_logs_20261015 -F '#{pane_pid} #{pane_current_command}'
  exit
fi
mkdir -p "$case_dir/files"
cd "$case_dir/files" || exit 2
exec > "$case_dir/worker.txt" 2>&1
trap 'printf "%s\n" "$?" > "$case_dir/worker_exit.txt"' EXIT
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
failures=0
run(){ local label=$1; shift; { printf '\n[%s] [root@localhost files]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; printf '%s\t%s\n' "$label" "$rc" >> "$case_dir/results.tsv"; if [[ $rc != 0 ]]; then failures=$((failures+1)); fi; } | tee -a "$case_dir/terminal.txt"; }
run events ps3cli /call show events logfile=events
run termlog ps3cli /call show termlog logfile=termlog
run smartlog ps3cli /call show smartlog logfile=test.log
run snapshot ps3cli /c0 get snapshot
run phyerror ps3cli /c1 /pall show all
find . -type f -printf '%P\t%s bytes\n' | sort | tee "$case_dir/file_sizes.txt"
find . -type f -exec sha256sum {} + | sort > "$case_dir/SHA256SUMS.txt"
date -Is > "$case_dir/CAPTURE_COMPLETE"
