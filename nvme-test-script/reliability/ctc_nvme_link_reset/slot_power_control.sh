#!/bin/bash
# Reused slot_power_write from the project's hotplug v3.5.3 runner.
# Keep this function byte-identical to the recorded source when possible.
set -u
if [[ $# -ne 4 || ! "$1" =~ ^[01]$ || ! "$2" =~ ^/sys/bus/pci/slots/[A-Za-z0-9_:.-]+/power$ ]]; then
    echo "Usage: $0 0|1 /sys/bus/pci/slots/ID/power EVIDENCE_DIR LABEL" >&2
    exit 2
fi
[[ "$4" =~ ^[A-Za-z0-9_-]+$ ]] || exit 2
OUTPUT_DIR=$3
POWER_WRITE_TIMEOUT=20
POWER_STATE_TIMEOUT=30
POWER_CONTROL_ERROR=""
mkdir -p -- "$OUTPUT_DIR"
log_run() { printf '[%s] %s\n' "$(date -Is)" "$*"; }

slot_power_write() {
    local value=$1 path=$2 evidence=$3 label=$4 result cancel writer seconds
    local actual deadline write_rc
    result="$evidence/power_write_$label.result"
    cancel="$evidence/power_write_$label.cancel"
    rm -f "$result" "$cancel"
    printf 'Requested=%s Path=%s Started=%s\n' "$value" "$path" "$(date -Is)" > "$evidence/power_write_$label.status"
    (
        local writer_rc restore_rc=0
        printf '%s\n' "$value" > "$path"
        writer_rc=$?
        if [[ "$value" == 0 && "$writer_rc" -eq 0 && -f "$cancel" ]]; then
            printf '1\n' > "$path"
            restore_rc=$?
            printf 'LateRestoreExit=%s Time=%s\n' "$restore_rc" "$(date -Is)" > "$evidence/power_write_$label.late_restore"
        fi
        printf 'WriteExit=%s\nFinished=%s\n' "$writer_rc" "$(date -Is)" > "$result"
        exit "$writer_rc"
    ) </dev/null >/dev/null 2>&1 &
    writer=$!
    for ((seconds=1; seconds<=POWER_WRITE_TIMEOUT; seconds++)); do
        if [[ -f "$result" ]]; then
            wait "$writer" 2>/dev/null || :
            cat "$result" >> "$evidence/power_write_$label.status"
            if grep -qx 'WriteExit=0' "$result"; then
                # The vendor driver acknowledges the request before delayed
                # work changes slot power. Verify hardware state separately.
                deadline=$((SECONDS + POWER_STATE_TIMEOUT))
                while (( SECONDS < deadline )); do
                    actual=$(cat "$path") || break
                    if [[ "$actual" == "$value" ]]; then
                        printf 'VerifiedPower=%s Time=%s\n' "$actual" "$(date -Is)" >> "$evidence/power_write_$label.status"
                        return 0
                    fi
                    sleep 0.2
                done
                POWER_CONTROL_ERROR="Slot_power_state_timeout_$label"
                printf 'StateExit=TIMEOUT Requested=%s Actual=%s Time=%s\n' "$value" "$actual" "$(date -Is)" >> "$evidence/power_write_$label.status"
                touch "$OUTPUT_DIR/power_control_timeout.flag"
                log_run "FAIL: slot power request returned but power did not become $value within $POWER_STATE_TIMEOUT seconds"
                return 124
            fi
            POWER_CONTROL_ERROR="Slot_power_write_failed_$label"
            return 1
        fi
        if (( seconds == POWER_WRITE_TIMEOUT - 1 )) && [[ "$value" == 0 ]]; then
            printf 'CANCEL_IF_WRITE_COMPLETES\n' > "$cancel"
        fi
        sleep 1
    done
    printf 'WriteExit=TIMEOUT WriterPID=%s Path=%s Value=%s Time=%s\n' "$writer" "$path" "$value" "$(date -Is)" >> "$evidence/power_write_$label.status"
    touch "$OUTPUT_DIR/power_control_timeout.flag"
    POWER_CONTROL_ERROR="Slot_power_write_timeout_$label"
    log_run "FAIL: slot power write timed out after $POWER_WRITE_TIMEOUT seconds; writer PID=$writer; no retry issued"
    return 124
}

slot_power_write "$1" "$2" "$3" "$4"
