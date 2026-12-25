#!/bin/bash
# Test: NVMe独立上下电功能测试
# Server: 10.8.149.29 (OS) / 10.8.149.28 (BMC)
# Drives: nvme0 (3.2T slot 39), nvme1 (6.4T slot 40)
# Steps: 5 rounds, echo 0/1 > slot/power, no poll_mode needed

set -o pipefail

RESULT_DIR="/tmp/result"
RUN_LOG="${RESULT_DIR}/run_log.txt"
RESULT_SUMMARY="${RESULT_DIR}/result_summary.log"

DRYRUN=false
GO=false
ROUNDS=5

declare -A NVME_SLOTS
NVME_SLOTS["nvme0"]="39"
NVME_SLOTS["nvme1"]="40"

declare -A NVME_BDF
NVME_BDF["nvme0"]="0000:a9:00.0"
NVME_BDF["nvme1"]="0000:aa:00.0"

declare -A NVME_LABEL
NVME_LABEL["nvme0"]="3.2T"
NVME_LABEL["nvme1"]="6.4T"

declare -A TEST_RESULTS

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dryrun) DRYRUN=true; shift ;;
        --go)     GO=true; shift ;;
        --rounds) ROUNDS="$2"; shift 2 ;;
        *)        echo "Unknown arg: $1"; exit 1 ;;
    esac
done

mkdir -p "$RESULT_DIR"

log() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $*"
    echo "$msg" | tee -a "$RUN_LOG"
}

record() {
    TEST_RESULTS["$1"]="$2"
    log "RESULT: $1 = $2"
}

collect_smart() {
    local dev=$1 label=$2 prefix=$3
    local dev_path="/dev/${dev}n1"
    local stxt="${RESULT_DIR}/${prefix}_smart_${label}.txt"
    local sjson="${RESULT_DIR}/${prefix}_smart_${label}.json"
    log "  SMART: $dev"
    nvme smart-log "$dev_path" > "$stxt" 2>&1
    nvme smart-log -o json "$dev_path" > "$sjson" 2>&1
}

get_speed() { lspci -s "$1" -vv 2>/dev/null | grep -i "LnkSta:" | head -1 | sed 's/^[[:space:]]*//'; }

power_off() {
    local slot=$1
    log "  Power OFF slot=$slot"
    if $DRYRUN; then echo "[DRYRUN] Would echo 0 > /sys/bus/pci/slots/${slot}/power"; return 0; fi
    echo 0 > "/sys/bus/pci/slots/${slot}/power" 2>&1
    local rc=$?
    log "    rc=$rc"
    return $rc
}

power_on() {
    local slot=$1
    log "  Power ON slot=$slot"
    if $DRYRUN; then echo "[DRYRUN] Would echo 1 > /sys/bus/pci/slots/${slot}/power"; return 0; fi
    echo 1 > "/sys/bus/pci/slots/${slot}/power" 2>&1
    local rc=$?
    log "    rc=$rc"
    return $rc
}

# === Test one round ===
test_round() {
    local dev=$1 slot=$2 bdf=$3 label=$4 round=$5
    local dev_path="/dev/${dev}n1"
    local failed=false

    log ""
    log "===== ROUND $round: $dev ($label) slot=$slot ====="

    # Step 1: Initial state
    log "[$round.1] Initial SMART + speed"
    collect_smart "$dev" "$label" "r${round}_initial"
    local spd_before=$(get_speed "$bdf")
    log "  Speed: $spd_before"

    # Step 2: Start FIO mixed 70r/30w in background (no command substitution!)
    log "[$round.2] Start FIO mixed 70r/30w"
    local fio_log="${RESULT_DIR}/r${round}_fio_mixed_${label}.log"
    if $DRYRUN; then
        log "  [DRYRUN] Would start FIO on $dev_path"
        local FIO_PID=""
    else
        fio --name=test --filename="$dev_path" --rw=randrw --rwmixread=70 \
            --bs=128k --iodepth=32 --numjobs=1 --direct=1 --group_reporting \
            --time_based --runtime=600 --output="$fio_log" &
        FIO_PID=$!
        log "  FIO PID=$FIO_PID"
    fi
    sleep 3

    # Step 3: Power off
    log "[$round.3] Power off"
    if ! power_off "$slot"; then
        log "  FAIL: power off"
        record "r${round}_${dev}_poweroff" "FAIL"
        [ -n "$FIO_PID" ] && kill "$FIO_PID" 2>/dev/null
        return 1
    fi
    record "r${round}_${dev}_poweroff" "PASS"

    # Step 4: Wait for drive to actually disappear, then power on
    log "[$round.4] Wait for $dev to disappear"
    local gone_waited=0
    while [ $gone_waited -lt 30 ]; do
        if [ ! -b "$dev_path" ]; then break; fi
        sleep 1
        gone_waited=$((gone_waited + 1))
    done
    log "  ls /dev/nvme*:"
    ls /dev/nvme* 2>&1 | tee -a "$RUN_LOG"
    if [ ! -b "$dev_path" ]; then
        log "  PASS: $dev disappeared (${gone_waited}s)"
        record "r${round}_${dev}_gone" "PASS"
    else
        log "  INFO: $dev still present after ${gone_waited}s"
        record "r${round}_${dev}_gone" "INFO"
    fi

    # Kill FIO
    [ -n "$FIO_PID" ] && kill "$FIO_PID" 2>/dev/null || true
    sleep 5

    # Step 5: Power on
    log "[$round.5] Power on"
    if ! power_on "$slot"; then
        log "  FAIL: power on"
        record "r${round}_${dev}_poweron" "FAIL"
        return 1
    fi
    record "r${round}_${dev}_poweron" "PASS"

    # Step 6: Wait for drive
    log "[$round.6] Wait for $dev"
    local waited=0
    while [ $waited -lt 60 ]; do
        if [ -b "$dev_path" ]; then break; fi
        sleep 1
        waited=$((waited + 1))
    done
    log "  ls /dev/nvme*:"
    ls /dev/nvme* 2>&1 | tee -a "$RUN_LOG"
    if [ -b "$dev_path" ]; then
        log "  PASS: $dev back (${waited}s)"
        record "r${round}_${dev}_reappear" "PASS"
    else
        log "  FAIL: $dev not back after ${waited}s"
        record "r${round}_${dev}_reappear" "FAIL"
        return 1
    fi
    sleep 3

    # Step 7: Check speed
    log "[$round.7] Check speed"
    local spd_after=$(get_speed "$bdf")
    log "  Speed: $spd_after"
    local gb=$(echo "$spd_before" | grep -oP 'Speed \K[^,]+')
    local ga=$(echo "$spd_after" | grep -oP 'Speed \K[^,]+')
    if [ "$gb" = "$ga" ] && [ -n "$gb" ]; then
        log "  PASS: speed unchanged ($gb)"
        record "r${round}_${dev}_speed" "PASS"
    else
        log "  WARN: speed $gb -> $ga"
        record "r${round}_${dev}_speed" "WARN"
    fi

    # Step 8: SMART after recovery
    log "[$round.8] SMART after recovery"
    collect_smart "$dev" "$label" "r${round}_recovered"

    # Step 9: FIO write verify
    log "[$round.9] FIO write verify"
    local fio_wlog="${RESULT_DIR}/r${round}_fio_write_${label}.log"
    if $DRYRUN; then
        log "  [DRYRUN] Would run FIO write"
    else
        fio --name=test --filename="$dev_path" --rw=write --bs=128k --iodepth=32 \
            --numjobs=1 --direct=1 --group_reporting --time_based --runtime=30 \
            --output="$fio_wlog" 2>&1
        local frc=$?
        if [ $frc -eq 0 ]; then
            log "  PASS: FIO write OK"
            record "r${round}_${dev}_write" "PASS"
        else
            log "  FAIL: FIO write rc=$frc"
            record "r${round}_${dev}_write" "FAIL"
            failed=true
        fi
    fi

    # Step 10: dmesg check
    local derr=$(dmesg | tail -30 | grep -ci "error\|fail\|BUG\|Call Trace" 2>/dev/null || echo 0)
    log "[$round.10] dmesg errors: $derr"

    if $failed; then
        log "ROUND $round $dev: FAIL"
        return 1
    else
        log "ROUND $round $dev: PASS"
        return 0
    fi
}

# === Main ===
main() {
    log "===== NVMe Independent Power On/Off Test ====="
    log "Time: $(date) | Host: $(hostname) | Kernel: $(uname -r)"
    log "DRYRUN=$DRYRUN GO=$GO ROUNDS=$ROUNDS"

    if $DRYRUN; then
        log "=== DRY RUN ==="
    elif ! $GO; then
        log "Use --go to execute or --dryrun to preview"
        exit 1
    fi

    # Prerequisites
    for tool in nvme fio lspci; do
        which "$tool" >/dev/null 2>&1 || { log "ERROR: $tool missing"; exit 1; }
    done
    for dev in nvme0 nvme1; do
        [ -b "/dev/${dev}n1" ] || { log "ERROR: /dev/${dev}n1 not found"; exit 1; }
    done
    log "Prerequisites OK"

    dmesg > "${RESULT_DIR}/dmesg.log" 2>&1
    if [ -f /var/log/messages ]; then
        cp /var/log/messages "${RESULT_DIR}/messages.log" 2>/dev/null || true
    elif [ -f /var/log/syslog ]; then
        cp /var/log/syslog "${RESULT_DIR}/messages.log" 2>/dev/null || true
    elif command -v journalctl >/dev/null 2>&1; then
        journalctl --no-pager > "${RESULT_DIR}/messages.log" 2>/dev/null || true
    fi

    local failures=0
    for round in $(seq 1 "$ROUNDS"); do
        for dev in nvme0 nvme1; do
            test_round "$dev" "${NVME_SLOTS[$dev]}" "${NVME_BDF[$dev]}" "${NVME_LABEL[$dev]}" "$round" || failures=$((failures + 1))
            sleep 3
        done
    done

    dmesg >> "${RESULT_DIR}/dmesg.log" 2>&1

    # Summary
    {
        echo "===== NVMe Power On/Off Test Summary ====="
        echo "Time: $(date) | Host: $(hostname) | Kernel: $(uname -r)"
        echo ""
        for key in $(echo "${!TEST_RESULTS[@]}" | tr ' ' '\n' | sort); do
            printf "  %-35s = %s\n" "$key" "${TEST_RESULTS[$key]}"
        done
        local p=$(printf '%s\n' "${TEST_RESULTS[@]}" | grep -c "PASS")
        local f=$(printf '%s\n' "${TEST_RESULTS[@]}" | grep -c "FAIL")
        echo ""
        echo "PASS: $p  FAIL: $f  Total failures: $failures"
        [ "$f" -gt 0 ] && echo "OVERALL: FAIL" || echo "OVERALL: PASS"
    } | tee -a "$RUN_LOG" > "$RESULT_SUMMARY"

    log "===== DONE ====="
}

main "$@"
