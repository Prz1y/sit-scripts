#!/bin/bash
# Failure injection only. The fio shell function below is not real fio output.
set -o pipefail
BASE="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE/validation/definitions.sh" "$BASE/ssd_fio_test.conf"
RESULT_DIR="$BASE/validation/failure_injection_$(date +%Y%m%d_%H%M%S)"
LOGS="$RESULT_DIR/logs"; mkdir -p "$LOGS"; RUNLOG="$LOGS/run.log"
MULTI_DISKS=(/nonexistent/injectedA /nonexistent/injectedB)
fio() {
    local arg output=""
    for arg in "$@"; do [[ "$arg" == --output=* ]] && output=${arg#--output=}; done
    printf '{"jobs":[{"error":5}]}\n' > "$output"
    return 0
}
run_multi() { echo 'UNEXPECTED_PERFORMANCE' >> "$RESULT_DIR/performance_started"; }
if run_ssd_multi; then echo 'FAIL: accepted fio job error'; exit 1; fi
[[ ! -e "$RESULT_DIR/performance_started" ]] || exit 1
[[ -z "$(find "$RESULT_DIR/precondition" -name '*.done' -print)" ]] || exit 1
printf 'INJECTION_OK: exit=0 with job.error=5 rejected; no performance phase started.\n'
# Generate the alternate six-hour random preparation job with a failing stub;
# do not run a six-hour workload during validation.
SSD_RANDOM_PRECONDITION=time
if run_ssd_precondition rand 8k; then echo 'FAIL: accepted failed time-mode preparation'; exit 1; fi
for jf in "$RESULT_DIR/precondition/"*time.fio; do
    grep -qx 'bs=8k' "$jf" && grep -qx 'time_based=1' "$jf" && grep -qx 'runtime=21600' "$jf" || exit 1
    if grep -q '^loops=' "$jf"; then exit 1; fi
done
printf 'INJECTION_OK: alternate mode generates test-BS randwrite, size=100%%, runtime=21600.\n'
