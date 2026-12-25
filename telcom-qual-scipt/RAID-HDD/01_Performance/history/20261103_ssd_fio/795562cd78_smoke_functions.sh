#!/bin/bash
# Validation only: exercise production functions on two disposable regular files.
# No production block-device preflight is bypassed in the shipped runner.
set -o pipefail
BASE="$(cd "$(dirname "$0")/.." && pwd)"
DEF="$BASE/validation/definitions.sh"
sed '/^# --- main --/,$d' "$BASE/hdd_fio_test.sh" > "$DEF"
source "$DEF" "$BASE/ssd_fio_test.conf"
export PATH="/mnt/c/Users/Prz1y/AppData/Local/Temp/raidprof-fio-runtime/fio-3.39:$PATH"
export LD_LIBRARY_PATH="/mnt/c/Users/Prz1y/AppData/Local/Temp/raidprof-fio-runtime/deps/usr/lib/x86_64-linux-gnu"
command -v fio
fio --version
WORK=$(mktemp -d /tmp/raidprof-smoke.XXXXXX)
truncate -s 8M "$WORK/ssdA" "$WORK/ssdB"
MULTI_DISKS=("$WORK/ssdA" "$WORK/ssdB")
SINGLE_DISK=""
RAMP_TIME=0 RUNTIME=1 PIP_TRY_INSTALL=0
RESULT_DIR="$BASE/validation/real_fio_$(date +%Y%m%d_%H%M%S)"
JSON_DIR="$RESULT_DIR/json" JOBF_DIR="$RESULT_DIR/jobfile" LOGS="$RESULT_DIR/logs"
mkdir -p "$JSON_DIR" "$JOBF_DIR" "$LOGS"
RUNLOG="$LOGS/run.log"
{
    echo "single_dev|$SINGLE_DISK"
    echo "multi_disks|$(IFS=,; echo "${MULTI_DISKS[*]}")"
    echo "run_single|$RUN_SINGLE"
    echo "multi_seqread|${MULTI_SEQREAD[*]}"
    echo "multi_seqwrite|${MULTI_SEQWRITE[*]}"
    echo "multi_randread|${MULTI_RANDREAD[*]}"
    echo "multi_randwrite|${MULTI_RANDWRITE[*]}"
} > "$RESULT_DIR/meta.txt"
printf 'VALIDATION_ONLY=temporary regular files, not SSD performance acceptance\n' > "$RESULT_DIR/VALIDATION_ONLY.txt"
if ! run_ssd_multi; then echo "SMOKE_FAILED: $RESULT_DIR"; exit 1; fi
[[ $OK_COUNT -eq 116 && $FAIL_COUNT -eq 0 ]] || { echo 'Wrong performance count'; exit 1; }
# Re-entry must skip completed preparation and completed performance points.
if ! run_ssd_multi; then echo 'RESUME_FAILED'; exit 1; fi
[[ $OK_COUNT -eq 116 && $SKIP_COUNT -eq 116 ]] || exit 1
run_collector "$RESULT_DIR" || exit 1
printf '%s\n' "$RESULT_DIR" > "$BASE/validation/latest_real_fio.txt"
printf 'SMOKE_OK: 116 performance results (58 x 2), 14 preparation results (7 x 2), resume skipped all completed work.\n'
