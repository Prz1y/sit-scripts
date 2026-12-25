#!/bin/bash

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="${SCRIPT_DIR}/system_identify_logs"

DMIDECODE_LOG="${LOG_DIR}/dmidecode_memory.log"
FREE_LOG="${LOG_DIR}/free_memory.log"
MEMINFO_LOG="${LOG_DIR}/meminfo.log"
DMESG_LOG="${LOG_DIR}/dmesg.log"
MESSAGES_LOG="${LOG_DIR}/messages.log"
MCELOG_LOG="${LOG_DIR}/mcelog.log"
BMC_SEL_LOG="${LOG_DIR}/bmc_sel.log"
SENSOR_LOG="${LOG_DIR}/sensor.log"
RESULT_FILE="${LOG_DIR}/result_summary.log"
CONSOLE_LOG="${LOG_DIR}/console_output.log"

MEM_TOLERANCE_PCT=3

KERNEL_CRITICAL="BUG:|Call Trace:|Oops:|Kernel panic|panic_on|corruption|Hardware Error|Machine.Check|NMI received|lockup|hung_task|RIP:.*kernel"

MEMORY_CRITICAL="EDAC.*(corrected|uncorrected)|mce:.*(uncorrected|corrected)|Hardware error.*memory|GHES.*memory|APEI.*memory|MCE.*memory|Uncorrected.*memory|Corrected.*memory"

check_root() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S')  This script must be run as root"
        exit 1
    fi
}

check_dependencies() {
    local missing=0
    for cmd in dmidecode free awk grep; do
        if ! command -v "$cmd" &>/dev/null; then
            echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S')  Missing dependency: $cmd"
            missing=1
        fi
    done
    if [ "$missing" -ne 0 ]; then
        exit 1
    fi
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  Dependencies OK (dmidecode / free / awk / grep)"
}

init_log_dir() {
    mkdir -p "$LOG_DIR"
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  Log directory: ${LOG_DIR}"
}

print_separator() {
    echo "============================================================"
}

print_sub_separator() {
    echo "------------------------------------------------------------"
}

collect_dmidecode_info() {
    echo ""
    print_separator
    echo "  Step 1: Collect dmidecode memory info (Result 1)"
    print_separator

    dmidecode -t memory > "$DMIDECODE_LOG" 2>&1
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  dmidecode raw output saved to: ${DMIDECODE_LOG}"

    local installed_count
    installed_count=$(grep -cE "^[[:space:]]*Size:[[:space:]]*[0-9]" "$DMIDECODE_LOG" || true)
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  Detected installed DIMM count: ${installed_count}"

    echo ""
    echo "--- Memory Module Summary ---"

    {
        echo "Manufacturer :"
        grep -i "Manufacturer:" "$DMIDECODE_LOG" | grep -v "NO DIMM\|Not Specified\|Unknown\|\[Empty\]" | sort -u | sed 's/^/    /'
        echo ""
        echo "Locator (slot) :"
        grep -B1 -E "^[[:space:]]*Size:[[:space:]]*[0-9]" "$DMIDECODE_LOG" | grep "Locator:" | sed 's/^/    /'
        echo ""
        echo "Part Number :"
        grep -i "Part Number:" "$DMIDECODE_LOG" | grep -v "NO DIMM\|Not Specified\|\[Empty\]" | sort -u | sed 's/^/    /'
        echo ""
        echo "Serial Number :"
        grep -i "Serial Number:" "$DMIDECODE_LOG" | grep -v "NO DIMM\|Not Specified\|\[Empty\]" | sort -u | sed 's/^/    /'
        echo ""
        echo "Size (per DIMM) :"
        grep -iE "^[[:space:]]*Size:" "$DMIDECODE_LOG" | grep -v "No Module Installed" | sort -u | sed 's/^/    /'
        echo ""
        echo "Speed (rated) :"
        grep -i "Speed:" "$DMIDECODE_LOG" | grep -v "Unknown" | sort -u | sed 's/^/    /'
        echo ""
        echo "Configured Clock Speed (actual) :"
        grep -i "Configured Clock Speed:" "$DMIDECODE_LOG" | sort -u | sed 's/^/    /'
        echo ""
        echo "Type :"
        grep -i "Type:" "$DMIDECODE_LOG" | grep -v "Unknown\|<OUT OF SPEC>" | sort -u | sed 's/^/    /'
        echo ""
        echo "Rank :"
        grep -i "Rank:" "$DMIDECODE_LOG" | grep -v "Unknown" | sort -u | sed 's/^/    /'
        echo ""
        echo "Data Width :"
        grep -i "Data Width:" "$DMIDECODE_LOG" | grep -v "Unknown" | sort -u | sed 's/^/    /'
    } 2>/dev/null || true

    echo ""
    echo "--------------------"
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  Result 1 data collected. Please manually verify against DIMM labels."
}

compute_expected_total_memory() {
    local total_kb=0

    while IFS= read -r line; do
        local raw_val
        raw_val=$(echo "$line" | sed -n 's/.*Size:[[:space:]]*\([0-9]\+\)[[:space:]]*\([A-Z]*\).*/\1 \2/p')
        if [ -z "$raw_val" ]; then
            continue
        fi
        local val unit
        val=$(echo "$raw_val" | awk '{print $1}')
        unit=$(echo "$raw_val" | awk '{print $2}')
        case "$unit" in
            GB)
                total_kb=$((total_kb + val * 1024 * 1024))
                ;;
            MB)
                total_kb=$((total_kb + val * 1024))
                ;;
            kB)
                total_kb=$((total_kb + val))
                ;;
        esac
    done < <(grep -E "^[[:space:]]*Size:[[:space:]]*[0-9]" "$DMIDECODE_LOG" | grep -v "No Module Installed")

    echo "$total_kb"
}

do_result2_check() {
    echo ""
    print_separator
    echo "  Step 2: Result 2 - Memory total capacity verification (free -h vs dmidecode)"
    print_separator

    free -h > "$FREE_LOG" 2>&1
    cp /proc/meminfo "$MEMINFO_LOG" 2>/dev/null || true
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  free -h output saved to: ${FREE_LOG}"
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  /proc/meminfo saved to: ${MEMINFO_LOG}"

    echo ""
    echo "--- free -h output ---"
    cat "$FREE_LOG"
    echo "-----------------------"

    local expected_kb
    expected_kb=$(compute_expected_total_memory)
    if [ -z "$expected_kb" ] || [ "$expected_kb" -eq 0 ]; then
        echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S')  Cannot parse total memory from dmidecode"
        echo "[RESULT2] FAIL - Unable to obtain expected memory capacity"
        return 1
    fi

    local expected_gb
    expected_gb=$(awk "BEGIN {printf \"%.2f\", $expected_kb / 1024 / 1024}")

    local memtotal_kb
    memtotal_kb=$(awk '/^MemTotal/ {print $2}' /proc/meminfo)
    if [ -z "$memtotal_kb" ] || [ "$memtotal_kb" -eq 0 ]; then
        echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S')  Cannot read MemTotal from /proc/meminfo"
        echo "[RESULT2] FAIL - Unable to obtain OS-recognized memory capacity"
        return 1
    fi

    local memtotal_gb
    memtotal_gb=$(awk "BEGIN {printf \"%.2f\", $memtotal_kb / 1024 / 1024}")

    echo ""
    echo "--- Capacity Comparison ---"
    echo "  dmidecode DIMM total:     ${expected_gb} GB  (expected)"
    echo "  /proc/meminfo MemTotal:   ${memtotal_gb} GB  (OS recognized)"
    echo ""

    local diff_kb
    diff_kb=$((expected_kb - memtotal_kb))
    local diff_gb
    diff_gb=$(awk "BEGIN {printf \"%.2f\", $diff_kb / 1024 / 1024}")
    local diff_pct
    diff_pct=$(awk "BEGIN {d=$expected_kb - $memtotal_kb; printf \"%.2f\", d / $expected_kb * 100}")

    echo "  Difference: ${diff_gb} GB (${diff_pct}%)"
    echo ""

    local pass=true

    if [ "$diff_kb" -gt 0 ]; then
        local diff_gb_abs diff_pct_abs
        diff_gb_abs=$(awk "BEGIN {printf \"%.2f\", $diff_kb / 1024 / 1024}")
        diff_pct_abs=$(awk "BEGIN {printf \"%.2f\", $diff_kb / $expected_kb * 100}")
        local is_over_tolerance
        is_over_tolerance=$(awk "BEGIN {print ($diff_kb / $expected_kb * 100 > $MEM_TOLERANCE_PCT) ? 1 : 0}")

        if [ "$is_over_tolerance" -eq 1 ]; then
            echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  OS recognized ${diff_gb_abs} GB (${diff_pct_abs}%) less than expected, exceeding ${MEM_TOLERANCE_PCT}% tolerance"
            pass=false
        else
            echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  Difference ${diff_gb_abs} GB (${diff_pct_abs}%) is within ${MEM_TOLERANCE_PCT}% tolerance, considered normal"
            echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  (OS available memory slightly less than DIMM total is expected due to kernel/BIOS reservation)"
        fi
    else
        echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  OS recognized capacity >= DIMM total, difference is reasonable"
    fi

    if $pass; then
        echo "[RESULT2] PASS - OS-recognized total memory matches expected (dmidecode=${expected_gb}GB, OS=${memtotal_gb}GB)"
        return 0
    else
        echo "[RESULT2] FAIL - OS-recognized total memory does not match expected (dmidecode=${expected_gb}GB, OS=${memtotal_gb}GB)"
        return 1
    fi
}

collect_dmesg() {
    echo ""
    print_sub_separator
    echo "  [3.1] Collect dmesg"
    print_sub_separator

    dmesg > "$DMESG_LOG" 2>&1 || true
    local lines
    lines=$(wc -l < "$DMESG_LOG" || echo 0)
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  dmesg saved to: ${DMESG_LOG} (${lines} lines)"

    local kernel_count=0
    local mem_count=0
    local has_anomaly=0

    kernel_count=$(grep -ciE "$KERNEL_CRITICAL" "$DMESG_LOG" || true)
    if [ -z "$kernel_count" ]; then kernel_count=0; fi

    mem_count=$(grep -ciE "$MEMORY_CRITICAL" "$DMESG_LOG" || true)
    if [ -z "$mem_count" ]; then mem_count=0; fi

    if [ "$kernel_count" -gt 0 ]; then
        echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  dmesg: ${kernel_count} kernel-critical entries found (BUG/Oops/panic/lockup/NMI/corruption...)"
        grep -inE "$KERNEL_CRITICAL" "$DMESG_LOG" | head -20 | while IFS= read -r line; do
            echo "    ${line}"
        done
        if [ "$kernel_count" -gt 20 ]; then
            echo "    ... (showing first 20, see ${DMESG_LOG} for full output)"
        fi
        has_anomaly=1
    fi

    if [ "$mem_count" -gt 0 ]; then
        echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  dmesg: ${mem_count} memory-related anomalies found (EDAC/MCE/Uncorrected/Corrected...)"
        grep -inE "$MEMORY_CRITICAL" "$DMESG_LOG" | head -20 | while IFS= read -r line; do
            echo "    ${line}"
        done
        if [ "$mem_count" -gt 20 ]; then
            echo "    ... (showing first 20, see ${DMESG_LOG} for full output)"
        fi
        has_anomaly=1
    fi

    if [ "$has_anomaly" -eq 0 ]; then
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  dmesg: no anomalies found"
        return 0
    else
        return 1
    fi
}

collect_messages() {
    echo ""
    print_sub_separator
    echo "  [3.2] Collect system messages (/var/log/messages / syslog / journalctl)"
    print_sub_separator

    local msg_src=""
    if [ -f /var/log/messages ]; then
        msg_src="/var/log/messages"
        cp /var/log/messages "$MESSAGES_LOG" 2>/dev/null || cat /var/log/messages > "$MESSAGES_LOG" 2>/dev/null || true
    elif [ -f /var/log/syslog ]; then
        msg_src="/var/log/syslog"
        cp /var/log/syslog "$MESSAGES_LOG" 2>/dev/null || cat /var/log/syslog > "$MESSAGES_LOG" 2>/dev/null || true
    elif command -v journalctl >/dev/null 2>&1; then
        msg_src="journalctl -b"
        journalctl -b --no-pager > "$MESSAGES_LOG" 2>&1 || true
    else
        echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  /var/log/messages, /var/log/syslog and journalctl not available, skipping"
        return 0
    fi

    local lines
    lines=$(wc -l < "$MESSAGES_LOG" || echo 0)
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  ${msg_src} saved to: ${MESSAGES_LOG} (${lines} lines)"

    local kernel_count=0
    local mem_count=0
    local has_anomaly=0

    kernel_count=$(grep -ciE "$KERNEL_CRITICAL" "$MESSAGES_LOG" || true)
    if [ -z "$kernel_count" ]; then kernel_count=0; fi

    mem_count=$(grep -ciE "$MEMORY_CRITICAL" "$MESSAGES_LOG" || true)
    if [ -z "$mem_count" ]; then mem_count=0; fi

    if [ "$kernel_count" -gt 0 ]; then
        echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  messages: ${kernel_count} kernel-critical entries found"
        grep -inE "$KERNEL_CRITICAL" "$MESSAGES_LOG" | head -20 | while IFS= read -r line; do
            echo "    ${line}"
        done
        if [ "$kernel_count" -gt 20 ]; then
            echo "    ... (showing first 20, see ${MESSAGES_LOG} for full output)"
        fi
        has_anomaly=1
    fi

    if [ "$mem_count" -gt 0 ]; then
        echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  messages: ${mem_count} memory-related anomalies found"
        grep -inE "$MEMORY_CRITICAL" "$MESSAGES_LOG" | head -20 | while IFS= read -r line; do
            echo "    ${line}"
        done
        if [ "$mem_count" -gt 20 ]; then
            echo "    ... (showing first 20, see ${MESSAGES_LOG} for full output)"
        fi
        has_anomaly=1
    fi

    if [ "$has_anomaly" -eq 0 ]; then
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  messages: no anomalies found"
        return 0
    else
        return 1
    fi
}

collect_mcelog() {
    echo ""
    print_sub_separator
    echo "  [3.3] Collect mcelog"
    print_sub_separator

    if ! command -v mcelog &>/dev/null; then
        echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  mcelog not installed, skipping"
        echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  Install with: yum install mcelog"
        return 0
    fi

    mcelog > "$MCELOG_LOG" 2>&1 || true
    local lines
    lines=$(wc -l < "$MCELOG_LOG" || echo 0)
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  mcelog saved to: ${MCELOG_LOG} (${lines} lines)"

    if [ "$lines" -gt 0 ]; then
        local has_real_event
        has_real_event=$(grep -ciE "HARDWARE ERROR|corrected|uncorrected|Machine check|STATUS" "$MCELOG_LOG" || true)
        if [ -n "$has_real_event" ] && [ "$has_real_event" -gt 0 ]; then
            echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  mcelog: MCE events detected!"
            echo "--- mcelog output ---"
            cat "$MCELOG_LOG"
            echo "---------------------"
            return 1
        fi
    fi

    echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  mcelog: no MCE events"
    return 0
}

collect_bmc_sel() {
    echo ""
    print_sub_separator
    echo "  [3.4] Collect BMC SEL log"
    print_sub_separator

    if ! command -v ipmitool &>/dev/null; then
        echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  ipmitool not installed, skipping BMC SEL collection"
        echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  Install with: yum install ipmitool"
        echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  Please export SEL log manually via BMC WebUI and inspect"
        return 0
    fi

    if ! ipmitool sel info &>/dev/null 2>&1; then
        echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  ipmitool cannot connect to BMC, please export SEL log via BMC WebUI"
        return 0
    fi

    ipmitool sel list > "$BMC_SEL_LOG" 2>&1 || true
    local lines
    lines=$(wc -l < "$BMC_SEL_LOG" || echo 0)
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  BMC SEL saved to: ${BMC_SEL_LOG} (${lines} lines)"

    if [ "$lines" -eq 0 ]; then
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  BMC SEL is empty, no events"
        return 0
    fi

    local mem_sel_count
    mem_sel_count=$(grep -iE "memory|dram|dimm|ecc|correctable|uncorrectable" "$BMC_SEL_LOG" | grep -viE "Presence Detected" | wc -l || true)
    if [ -z "$mem_sel_count" ]; then
        mem_sel_count=0
    fi

    if [ "$mem_sel_count" -gt 0 ]; then
        echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  BMC SEL: ${mem_sel_count} memory-related events found (excluding Presence Detected):"
        grep -inE "memory|dram|dimm|ecc|correctable|uncorrectable" "$BMC_SEL_LOG" | grep -viE "Presence Detected" | head -30 | while IFS= read -r line; do
            echo "    ${line}"
        done
        if [ "$mem_sel_count" -gt 30 ]; then
            echo "    ... (showing first 30, see ${BMC_SEL_LOG} for full output)"
        fi
        return 1
    else
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  BMC SEL: no memory-related events found"
        return 0
    fi
}

collect_bmc_sensor() {
    echo ""
    print_sub_separator
    echo "  [3.5] Collect BMC sensor info (supplementary, not included in pass/fail)"
    print_sub_separator

    if ! command -v ipmitool &>/dev/null; then
        echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  ipmitool not installed, skipping sensor collection"
        return 0
    fi

    if ! ipmitool sdr list &>/dev/null 2>&1; then
        echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  ipmitool cannot retrieve sensor data"
        return 0
    fi

    ipmitool sdr list > "$SENSOR_LOG" 2>&1 || true
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  Sensor data saved to: ${SENSOR_LOG}"

    local critical_sensors
    critical_sensors=$(grep -ciE "\| *cr " "$SENSOR_LOG" || true)
    local nonrecoverable_sensors
    nonrecoverable_sensors=$(grep -ciE "\| *nr " "$SENSOR_LOG" || true)

    if [ -z "$critical_sensors" ]; then critical_sensors=0; fi
    if [ -z "$nonrecoverable_sensors" ]; then nonrecoverable_sensors=0; fi

    local alert_total=$((critical_sensors + nonrecoverable_sensors))
    if [ "$alert_total" -gt 0 ]; then
        echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  Sensor alerts detected: cr=${critical_sensors} nr=${nonrecoverable_sensors}"
        grep -iE "\| *cr |\| *nr " "$SENSOR_LOG" | head -20 | while IFS= read -r line; do
            echo "    ${line}"
        done
    else
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Sensors: no cr/nr alerts"
    fi
}

do_result3_check() {
    echo ""
    print_separator
    echo "  Step 3: Result 3 - Host log anomaly detection"
    print_separator

    local dmesg_ret=0
    local messages_ret=0
    local mcelog_ret=0
    local bmc_sel_ret=0

    collect_dmesg || dmesg_ret=$?

    collect_messages || messages_ret=$?

    collect_mcelog || mcelog_ret=$?

    collect_bmc_sel || bmc_sel_ret=$?

    collect_bmc_sensor

    echo ""
    print_sub_separator
    echo "  Result 3 summary:"
    print_sub_separator

    if [ "$dmesg_ret" -ne 0 ] || [ "$messages_ret" -ne 0 ] || [ "$mcelog_ret" -ne 0 ] || [ "$bmc_sel_ret" -ne 0 ]; then
        echo "[RESULT3] FAIL - Host log anomalies detected:"
        [ "$dmesg_ret" -ne 0 ]    && echo "  - dmesg: critical keywords found"
        [ "$messages_ret" -ne 0 ] && echo "  - messages: critical keywords found"
        [ "$mcelog_ret" -ne 0 ]   && echo "  - mcelog: MCE events found"
        [ "$bmc_sel_ret" -ne 0 ]  && echo "  - BMC SEL: memory-related events found"
        return 1
    else
        echo "[RESULT3] PASS - No anomalies in host logs"
        return 0
    fi
}

generate_summary() {
    local result2_ret=$1
    local result3_ret=$2

    echo ""
    print_separator
    echo "  Test Result Summary"
    print_separator
    echo ""

    if [ "$result2_ret" -eq 0 ]; then
        echo "  [Result 2] PASS - OS-recognized total memory matches expected"
    else
        echo "  [Result 2] FAIL - OS-recognized total memory does not match expected"
    fi

    if [ "$result3_ret" -eq 0 ]; then
        echo "  [Result 3] PASS - No anomalies in host logs"
    else
        echo "  [Result 3] FAIL - Host log anomalies detected"
    fi

    echo ""
    print_sub_separator
    if [ "$result2_ret" -eq 0 ] && [ "$result3_ret" -eq 0 ]; then
        echo "  [OVERALL] PASS - System identification test passed"
    else
        echo "  [OVERALL] FAIL - System identification test failed, please inspect logs above"
    fi
    print_sub_separator

    {
        echo "===== System Identification Test Summary ====="
        echo "Execution time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo ""
        if [ "$result2_ret" -eq 0 ]; then
            echo "[Result 2] PASS - OS-recognized total memory matches expected"
        else
            echo "[Result 2] FAIL - OS-recognized total memory does not match expected"
        fi
        if [ "$result3_ret" -eq 0 ]; then
            echo "[Result 3] PASS - No anomalies in host logs"
        else
            echo "[Result 3] FAIL - Host log anomalies detected"
        fi
        echo ""
        if [ "$result2_ret" -eq 0 ] && [ "$result3_ret" -eq 0 ]; then
            echo "[OVERALL] PASS"
        else
            echo "[OVERALL] FAIL"
        fi
    } > "$RESULT_FILE"

    echo ""
    echo "  Intermediate file list:"
    echo "    [Result 1 raw data]  ${DMIDECODE_LOG}"
    echo "    [free -h output]     ${FREE_LOG}"
    echo "    [meminfo snapshot]   ${MEMINFO_LOG}"
    echo "    [dmesg log]          ${DMESG_LOG}"
    echo "    [messages log]       ${MESSAGES_LOG}"
    echo "    [mcelog log]         ${MCELOG_LOG}"
    echo "    [BMC SEL log]        ${BMC_SEL_LOG}"
    echo "    [Sensor data]        ${SENSOR_LOG}"
    echo "    [Summary file]       ${RESULT_FILE}"
    echo "    [Full console log]   ${CONSOLE_LOG}"
    print_separator
}

main() {
    check_root
    check_dependencies
    init_log_dir

    exec &> >(tee -a "$CONSOLE_LOG")

    echo ""
    echo "============================================================"
    echo "  Case #2 - System Identification Test"
    echo "  Memory compatibility test with CTyunOS"
    echo "  Execution time: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "============================================================"

    collect_dmidecode_info

    local result2_ret=0
    do_result2_check || result2_ret=$?

    local result3_ret=0
    do_result3_check || result3_ret=$?

    generate_summary "$result2_ret" "$result3_ret"

    if [ "$result2_ret" -eq 0 ] && [ "$result3_ret" -eq 0 ]; then
        exit 0
    else
        exit 1
    fi
}

main "$@"
