#!/usr/bin/env bash
# Stop the active AVL pressure supervisor cleanly and verify shutdown.
# Usage: stop-avl-run.sh <result_dir>
# Sends SIGTERM to the run-avl-pressure.py supervisor only; the supervisor
# itself terminates its workers and the dmesg watcher, writes the final
# status.json (state=INTERRUPTED) and the closing dmesg evidence. Nothing
# is deleted. Read-only apart from the SIGTERM.
set -u
R="${1:?usage: stop-avl-run.sh <result_dir>}"
PAT='python3 -u /root/hygon-avl-610407-004/run-avl-pressure.py'
PIDS="$(pgrep -f "$PAT" || true)"
if [ -z "$PIDS" ]; then
  echo "supervisor=none"
else
  echo "supervisor_before: $(pgrep -af "$PAT" | tr '\n' ' | ')"
  for p in $PIDS; do kill -TERM "$p"; done
  LEFT="$PIDS"
  for i in $(seq 1 40); do
    sleep 1
    LEFT="$(pgrep -f "$PAT" || true)"
    [ -z "$LEFT" ] && break
  done
  echo "supervisor_after=${LEFT:-none} waited=${i}s"
fi
sleep 2
echo "memtester_procs=$(pgrep -c -x memtester || true)"
echo "dmesg_watcher=$(pgrep -c -f 'dmesg --follow-new' || true)"
echo "tmux_sessions=$(tmux ls 2>/dev/null | tr '\n' ' ')"
python3 - "$R/status.json" <<'PYEOF'
import json, sys
try:
    s = json.load(open(sys.argv[1]))
except Exception as e:
    print(f"status_json_read_error={e}")
    raise SystemExit(0)
for k in ("state", "requested_duration_complete", "elapsed_pressure_seconds",
          "pressure_seconds", "finished_sgt", "observed_boot_id", "boot_id",
          "tool_logs_with_errors", "issue", "evidence_issue", "process_exit_codes",
          "dmesg_reader_active_at_end"):
    if k in s:
        print(f"{k}={s[k]}")
PYEOF
if [ -f "$R/dmesg_after.log" ]; then echo "dmesg_after_present=yes"; else echo "dmesg_after_present=no"; fi
if [ -f "$R/dmesg_memory_candidates.log" ]; then echo "dmesg_candidates_lines=$(wc -l < "$R/dmesg_memory_candidates.log")"; fi
exit 0
