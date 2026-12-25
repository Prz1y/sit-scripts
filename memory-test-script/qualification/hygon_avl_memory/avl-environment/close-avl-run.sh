#!/usr/bin/env bash
# Close-out gates and archive for one completed AVL pressure run.
# Usage: close-avl-run.sh <result_dir> <launcher_log>
# Checks the runner's final status.json gates first; on any failure prints
# GATES_FAIL and exits 1 without archiving. On success packs the run
# directory plus the launcher log into one tar.gz beside the run directory
# and prints the archive path with its SHA-256. Read-only toward the run.
set -u
R="${1:?usage: close-avl-run.sh <result_dir> <launcher_log>}"
L="${2:?usage: close-avl-run.sh <result_dir> <launcher_log>}"
if [ ! -f "$R/status.json" ]; then echo "GATES_FAIL missing $R/status.json"; exit 1; fi
GATES="$(python3 - "$R/status.json" <<'PYEOF'
import json, sys
s = json.load(open(sys.argv[1]))
errs = []
if s.get("case") != "memtester":
    errs.append(f"case={s.get('case')}")
if s.get("state") != "DURATION_COMPLETE":
    errs.append(f"state={s.get('state')}")
if not s.get("requested_duration_complete"):
    errs.append("requested_duration_complete=false")
ps = s.get("pressure_seconds")
if not isinstance(ps, (int, float)) or ps < 172800:
    errs.append(f"pressure_seconds={ps}")
if s.get("tool_logs_with_errors") != []:
    errs.append(f"tool_logs_with_errors={s.get('tool_logs_with_errors')}")
if s.get("boot_id") != s.get("observed_boot_id"):
    errs.append("boot_id changed during run")
if s.get("alive_processes"):
    errs.append(f"alive_processes={s.get('alive_processes')}")
if s.get("issue"):
    errs.append(f"issue={s['issue']}")
if s.get("evidence_issue"):
    errs.append(f"evidence_issue={s['evidence_issue']}")
print(("GATES_PASS" if not errs else "GATES_FAIL") +
      f" serial={s.get('serial')} host={s.get('host')} finished_sgt={s.get('finished_sgt')}" +
      f" pressure_seconds={ps} workers={s.get('tool_processes')}" +
      (f" | {'; '.join(errs)}" if errs else ""))
PYEOF
)"
echo "$GATES"
echo "df_root=$(df -h /root | tail -n 1 | tr -s ' ')"
for f in invocation.json dmidecode-memory.txt dmesg_before.log dmesg_window.log dmesg_after.log dmesg_memory_candidates.log; do
  if [ -f "$R/$f" ]; then echo "evidence_present=$f $(stat -c %s "$R/$f")B"; else echo "evidence_MISSING=$f"; fi
done
echo "worker_logs=$(ls "$R"/memtester_cpu*.log 2>/dev/null | wc -l)"
if [ -f "$R/dmesg_memory_candidates.log" ]; then
  echo "dmesg_memory_candidates_lines=$(wc -l < "$R/dmesg_memory_candidates.log")"
fi
if [ ! -f "$L" ]; then echo "launcher_log_MISSING=$L"; fi
case "$GATES" in GATES_PASS*) ;; *) exit 1 ;; esac
SERIAL="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["serial"])' "$R/status.json")"
NAME="$(basename "$R")"
BASE="$(dirname "$R")"
OUT="/root/${SERIAL}_CXMR4E832R8AS-CB1C_${NAME}.tar.gz"
if [ -e "$OUT" ]; then echo "ARCHIVE_EXISTS $OUT"; exit 1; fi
tar -czf "${OUT}.tmp" -C "$BASE" "$NAME" "$(basename "$L")" && mv "${OUT}.tmp" "$OUT" || { rm -f "${OUT}.tmp"; echo "TAR_FAIL"; exit 1; }
sha256sum "$OUT" | tee "${OUT}.sha256"
echo "ARCHIVE_READY $OUT"
exit 0
