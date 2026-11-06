#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="$SCRIPT_DIR/$(basename -- "${BASH_SOURCE[0]}")"
RUNNER="$SCRIPT_DIR/nvme_hotplug_unified_v2.sh"
MODEL="CTC CTCU43A216T400"
EXPECTED_SNS=(
    "100301028269100003"
    "100301028269100004"
    "100301028269100001"
    "100301028269100002"
)

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    cat <<'EOF'
Usage: CTC_LOOPS=10 bash run_R059_R064_auto.sh

Resolves the four configured CTC 6.4T serial numbers and starts R059-R064
in a detached tmux session. Default: ten cycles per drive per case.
The main runner writes each case under Test_Result_Batch_<timestamp>.
EOF
    exit 0
fi

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

resolve_devices() {
    local ctc_count=0 node serial model sn
    local -A by_serial=()
    local -a devices=()

    for node in /sys/class/block/nvme*n[0-9]*; do
        [[ "${node##*/}" =~ ^nvme[0-9]+n[0-9]+$ ]] || continue
        [[ -r "$node/device/serial" && -r "$node/device/model" ]] || continue
        serial="$(tr -d '[:space:]' < "$node/device/serial")"
        model="$(sed 's/[[:space:]]*$//' "$node/device/model")"
        [[ "$model" == "$MODEL" ]] || continue
        ctc_count=$((ctc_count + 1))
        [[ -z "${by_serial[$serial]+present}" ]] || die "Duplicate CTC serial: $serial"
        by_serial[$serial]="${node##*/}"
    done

    [[ "$ctc_count" -eq "${#EXPECTED_SNS[@]}" ]] ||
        die "Expected ${#EXPECTED_SNS[@]} CTC 6.4T drives, found $ctc_count"

    for sn in "${EXPECTED_SNS[@]}"; do
        [[ -n "${by_serial[$sn]:-}" ]] || die "Expected target serial is missing: $sn"
        devices+=("${by_serial[$sn]}")
    done

    local IFS=,
    printf '%s' "${devices[*]}"
}

check_idle() {
    local comm args
    local -a busy=()
    while read -r comm args; do
        case "$comm" in
            fio|spdk_nvme_perf) busy+=("$comm $args") ;;
        esac
        case "$args" in
            *nvme_hotplug_unified_v2.sh*) busy+=("$comm $args") ;;
        esac
    done < <(ps -eo comm=,args=)

    (( ${#busy[@]} == 0 )) || {
        printf 'ERROR: test workload already running:\n%s\n' "${busy[*]}" >&2
        return 1
    }
}

if [[ "$EUID" -ne 0 ]]; then
    die "Run as root."
fi
[[ -x "$RUNNER" ]] || die "Missing main runner: $RUNNER"
command -v tmux >/dev/null || die "tmux is required."

LOOPS="${CTC_LOOPS:-10}"
[[ "$LOOPS" =~ ^[1-9][0-9]*$ ]] || die "CTC_LOOPS must be a positive integer."
check_idle || exit 1

if [[ "${1:-}" != "--worker" ]]; then
    [[ "$#" -eq 0 ]] || die "Usage: CTC_LOOPS=10 $0"
    devices="$(resolve_devices)"
    session="ctc_r059_r064_$(date +%Y%m%d_%H%M%S)"
    run_dir="$SCRIPT_DIR/Batch_Orchestration/$session"
    mkdir -p "$run_dir"

    {
        printf 'Session=%s\nStarted=%s\nLoopsPerDrive=%s\n' "$session" "$(date -Is)" "$LOOPS"
        printf 'Devices=%s\n' "$devices"
        nvme list
    } > "$run_dir/launch.txt"

    worker_cmd="bash $(printf '%q' "$SCRIPT_PATH") --worker $(printf '%q' "$session") $(printf '%q' "$devices") $(printf '%q' "$LOOPS")"
    tmux new-session -d -s "$session" "$worker_cmd" ||
        die "Could not start tmux session $session"
    printf 'Started session: %s\nLog directory: %s\n' "$session" "$run_dir"
    printf 'Attach: tmux attach-session -t %s\n' "$session"
    exit 0
fi

[[ "$#" -eq 4 ]] || die "Invalid worker arguments."
session="$2"
devices="$3"
LOOPS="$4"
run_dir="$SCRIPT_DIR/Batch_Orchestration/$session"
mkdir -p "$run_dir"
exec > >(tee -a "$run_dir/controller.log") 2>&1

printf 'Started=%s\nSession=%s\n' "$(date -Is)" "$session"
check_idle
current_devices="$(resolve_devices)"
[[ "$current_devices" == "$devices" ]] ||
    die "CTC drive-to-namespace mapping changed before execution. Expected $devices; found $current_devices."

printf 'R059-R064 sequence: violent/no-IO/fast, violent/no-IO/slow, violent/IO/slow, notified/no-IO/fast, notified/no-IO/slow, notified/IO/slow.\n'
printf 'Execution method: automatic slot power. Cycles per drive per case: %s.\n' "$LOOPS"
printf 'Main runner: %s\n' "$RUNNER"

set +e
bash "$RUNNER" --batch-auto --devices "$devices" --loops "$LOOPS"
runner_rc=$?
set -e

latest_batch="$(find "$SCRIPT_DIR/" -maxdepth 1 -type d -name 'Test_Result_Batch_*' -printf '%T@ %p\n' | sort -n | tail -n 1 | cut -d' ' -f2-)"
{
    printf 'Finished=%s\nExitCode=%s\n' "$(date -Is)" "$runner_rc"
    printf 'BatchResultDirectory=%s\n' "$latest_batch"
} > "$run_dir/run_status.txt"
printf 'Finished=%s ExitCode=%s\nBatchResultDirectory=%s\n' "$(date -Is)" "$runner_rc" "$latest_batch"
exit "$runner_rc"

