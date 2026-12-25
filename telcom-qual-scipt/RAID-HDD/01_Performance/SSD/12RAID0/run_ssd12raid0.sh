#!/bin/bash
# Persistent runner for one authorized 12 independent single-disk RAID0 performance campaign with SSD preparation.
set -o pipefail
ROOT=/root/raidprof
RESULT_DIR="${1:?missing result directory}"
case "$RESULT_DIR" in /root/raidprof/hdd_fio_*) ;; *) exit 2 ;; esac
exec 9>"$ROOT/.ssd12raid0.lock"
flock -n 9 || { echo 'Another SSD runner owns the lock'; exit 3; }
mkdir -p "$RESULT_DIR/logs" "$RESULT_DIR/inputs"
printf 'START=%s\nRESULT_DIR=%s\n' "$(date --iso-8601=seconds)" "$RESULT_DIR" > "$RESULT_DIR/runner_state.txt"
python3 "$ROOT/verify_ssd12raid0_targets.py" "$RESULT_DIR/before" > "$RESULT_DIR/guard.log" 2>&1
GUARD_RC=$?
if [[ $GUARD_RC -ne 0 ]]; then
    printf 'GUARD_EXIT_CODE=%s\n' "$GUARD_RC" >> "$RESULT_DIR/runner_state.txt"
    exit "$GUARD_RC"
fi
cp -p "$ROOT/hdd_fio_test.sh" "$ROOT/ssd_12raid0_fio_test.conf" "$RESULT_DIR/inputs/"
sha256sum "$RESULT_DIR/inputs/"* > "$RESULT_DIR/inputs/SHA256SUMS.txt"
# Performance IO remains owned by the original runner; monitoring is read-only.
stdbuf -oL iostat -dxmt -y 60 > "$RESULT_DIR/logs/iostat_60s.log" 2>&1 &
MON_PID=$!
trap 'kill "$MON_PID" 2>/dev/null || true' EXIT
printf 'COMMAND=bash %s/hdd_fio_test.sh %s/ssd_12raid0_fio_test.conf --resume %s\n' "$ROOT" "$ROOT" "$RESULT_DIR" >> "$RESULT_DIR/runner_state.txt"
bash "$ROOT/hdd_fio_test.sh" "$ROOT/ssd_12raid0_fio_test.conf" --resume "$RESULT_DIR" > "$RESULT_DIR/console.log" 2>&1 &
DRIVER_PID=$!
printf 'DRIVER_PID=%s\nFORMAL_START=%s\n' "$DRIVER_PID" "$(date --iso-8601=seconds)" >> "$RESULT_DIR/runner_state.txt"
wait "$DRIVER_PID"
TEST_RC=$?
printf 'TEST_EXIT_CODE=%s\nTEST_END=%s\n' "$TEST_RC" "$(date --iso-8601=seconds)" >> "$RESULT_DIR/runner_state.txt"
kill "$MON_PID" 2>/dev/null || true
wait "$MON_PID" 2>/dev/null || true
python3 "$ROOT/verify_ssd12raid0_targets.py" "$RESULT_DIR/after" --after > "$RESULT_DIR/after_snapshot.log" 2>&1
printf 'AFTER_SNAPSHOT_EXIT_CODE=%s\n' "$?" >> "$RESULT_DIR/runner_state.txt"
python3 - "$RESULT_DIR" "$TEST_RC" <<'PY'
from pathlib import Path
import json,csv,sys
from openpyxl import load_workbook
r=Path(sys.argv[1]);error=None
try:
    assert int(sys.argv[2])==0,'Test driver returned a failure'
    results=list((r/'json').glob('*.json'));prep=list((r/'precondition').glob('*.json'))
    assert len(results)==696,(len(results),'expected 58 x 12')
    assert len(prep)==84,(len(prep),'expected 7 x 12')
    for p in results+prep:
        d=json.loads(p.read_text());assert d['jobs'] and all(j['error']==0 for j in d['jobs']),str(p)
    for p in prep:
        assert p.with_name(p.name+'.done').is_file(),str(p)
        assert p.with_name(p.name+'.exit').read_text().strip()=='0',str(p)
    assert (r/'missing_points.txt').read_text()==''
    rows=list(csv.DictReader((r/'summary_multi.csv').open(encoding='utf-8-sig')))
    assert len(rows)==696,len(rows)
    wb=load_workbook(r/'HDD_test_report.xlsx',read_only=True,data_only=True);wb.close()
except Exception as exc:error=repr(exc)
out={'execution':'completed' if error is None else 'incomplete_or_failed','driver_exit':int(sys.argv[2]),'error':error,'formal_verdict':'Requires review of recorded case results and before/after evidence'}
(r/'completion_check.json').write_text(json.dumps(out,indent=2))
print(json.dumps(out))
sys.exit(1 if error else 0)
PY
FINAL_RC=$?
printf 'COMPLETION_CHECK_EXIT_CODE=%s\nFINISHED=%s\n' "$FINAL_RC" "$(date --iso-8601=seconds)" >> "$RESULT_DIR/runner_state.txt"
exit "$FINAL_RC"
