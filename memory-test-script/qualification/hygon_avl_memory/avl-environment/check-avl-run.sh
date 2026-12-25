#!/usr/bin/env bash
# Read-only health check for an AVL pressure run directory (run-avl-pressure.py).
# Usage: bash check-avl-run.sh <result_dir>
# Reports process counts, selected status.json keys, worker log freshness,
# tail-window FAIL markers, and dmesg ECC candidates. Changes nothing.
set -u
R="${1:?usage: check-avl-run.sh <result_dir>}"
echo "host=$(hostname) now_local=$(date '+%Y-%m-%d %H:%M:%S %z') now_sgt=$(TZ=Asia/Singapore date '+%Y-%m-%d %H:%M:%S %z')"
echo "boot_id=$(cat /proc/sys/kernel/random/boot_id)"
echo "memtester_procs=$(pgrep -c -x memtester || true)"
echo "stressapptest_procs=$(pgrep -c -x stressapptest || true)"
echo "supervisor=$(pgrep -af 'run-avl-pressure.py' | head -n 2 | tr '\n' ' ')"
echo "dmesg_watcher=$(pgrep -c -f 'dmesg --follow-new' || true)"
echo "tmux_sessions=$(tmux ls 2>/dev/null | tr '\n' ' ')"
python3 - "$R/status.json" <<'PYEOF'
import json, sys
try:
    s = json.load(open(sys.argv[1]))
except Exception as e:
    print(f"status_json_read_error={e}")
    raise SystemExit(0)
keys = ("state", "case", "mode", "host", "serial", "product", "kernel", "boot_id", "observed_boot_id",
        "requested_seconds", "started_sgt", "tool_launch_sgt", "pressure_start_sgt", "estimated_end_sgt",
        "updated_sgt", "elapsed_pressure_seconds", "alive_processes", "ready_processes", "tool_processes",
        "mib_per_worker", "memory_threads", "requested_memory_mib", "physical_cores",
        "tool_rc", "tool_reported_seconds", "tool_logs_with_errors", "requested_duration_complete",
        "process_exit_codes", "dmesg_reader_active_at_end", "finished_sgt", "issue", "evidence_issue")
for k in keys:
    if k in s:
        print(f"{k}={s[k]}")
print(f"pids_count={len(s.get('pids', []))}")
PYEOF
if ls "$R"/memtester_cpu*.log >/dev/null 2>&1; then
  echo "worker_logs=$(ls "$R"/memtester_cpu*.log | wc -l)"
  echo "stale_logs_15m=$(find "$R" -name 'memtester_cpu*.log' -mmin +15 | wc -l)"
  echo "worker_log_total_kib=$(du -skc "$R"/memtester_cpu*.log | tail -n 1 | cut -f1)"
  fails=0
  for f in "$R"/memtester_cpu*.log; do
    n="$(tail -c 65536 "$f" | grep -acE 'FAILURE|FAIL:' || true)"
    if [ "${n:-0}" -gt 0 ]; then echo "fail_tail64k=$f:$n"; fi
    fails=$((fails + ${n:-0}))
  done
  echo "fail_markers_tail64k_total=$fails"
elif [ -f "$R/stressapptest.log" ]; then
  echo "sat_log_kib=$(( $(stat -c %s "$R/stressapptest.log") / 1024 ))"
  echo "sat_log_tail:"
  tail -n 5 "$R/stressapptest.log" | sed 's/^/  /'
fi
if [ -f "$R/dmesg_window.log" ]; then
  echo "dmesg_window_kib=$(( $(stat -c %s "$R/dmesg_window.log") / 1024 ))"
  echo "dmesg_ecc_candidates=$(grep -aiEc 'hardware error|machine check|memory error|memory failure|uncorrectable|corrected error|\bECC\b|\bEDAC\b|\bUE\b|\bCE\b' "$R/dmesg_window.log" || true)"
  echo "dmesg_tail:"
  tail -n 3 "$R/dmesg_window.log" | sed 's/^/  /'
fi
exit 0
