#!/bin/bash
# ============================================================================
# NVMe 硬盘 Error Log 查询、Smart Log 信息收集功能测试
# 测试范围: nvme0n1 ~ nvme3n1
# ============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="${SCRIPT_DIR}/nvme_error_smart_logs_$(date +%Y%m%d_%H%M%S)"

NVME_DEVS=("nvme0n1" "nvme1n1" "nvme2n1" "nvme3n1")

CONSOLE_LOG="${LOG_DIR}/console_output.log"
RESULT_FILE="${LOG_DIR}/result_summary.log"

declare -A TEST_RESULTS
OVERALL_PASS=true

# ============================================================================
# 初始化
# ============================================================================

init_log_dir() {
    mkdir -p "$LOG_DIR"
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Log directory created: $LOG_DIR"
}

# ============================================================================
# 依赖检查
# ============================================================================

check_dependencies() {
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Checking dependencies..."
    if ! command -v nvme &>/dev/null; then
        echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S')  nvme-cli is not installed. Please install: yum install nvme-cli"
        exit 1
    fi
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  nvme-cli version: $(nvme version 2>&1 | head -1)"
}

# ============================================================================
# 设备检查
# ============================================================================

check_devices() {
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Checking NVMe devices..."
    for dev in "${NVME_DEVS[@]}"; do
        local dev_path="/dev/${dev}"
        if [ -b "$dev_path" ]; then
            echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Device $dev_path: FOUND"
        else
            echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  Device $dev_path: NOT FOUND, will skip"
        fi
    done
}

# ============================================================================
# Test 1: Error Log 查询
# 预期结果A: 命令执行不报错，有 Error Log 的可以正常收集
# ============================================================================

do_error_log_test() {
    echo ""
    echo "========== Test: Error Log Query =========="
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  nvme error-log /dev/nvmeX"

    for dev in "${NVME_DEVS[@]}"; do
        local dev_path="/dev/${dev}"
        local log_file="${LOG_DIR}/${dev}_error_log.txt"

        if [ ! -b "$dev_path" ]; then
            echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path does not exist, skipping"
            TEST_RESULTS["${dev}_error_log"]="SKIP"
            continue
        fi

        echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Querying Error Log for $dev_path ..."
        echo "Command: nvme error-log $dev_path" > "$log_file"
        echo "========================================" >> "$log_file"

        if nvme error-log "$dev_path" >> "$log_file" 2>&1; then
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Error Log: PASS (command succeeded)"
            TEST_RESULTS["${dev}_error_log"]="PASS"
            local entry_count=$(grep -c 'Entry\[.*\]' "$log_file" 2>/dev/null || echo "0")
            echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Error Log entry count: $entry_count"
        else
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Error Log: FAIL (command returned error)"
            TEST_RESULTS["${dev}_error_log"]="FAIL"
            OVERALL_PASS=false
        fi
    done
}

# ============================================================================
# Test 2: Smart Log 查询
# 预期结果B: 能获取到 Critical Warning / Composite Temperature / Available Spare /
#   Available Spare Threshold / Percentage Used / Data Units Read /
#   Data Units Written / Host Read Commands / Host Write Commands /
#   Controller Busy Time / Power Cycles / Power On Hours / Unsafe Shutdowns /
#   Media and Data Integrity Errors / Number of Error Information Log Entries
# ============================================================================

do_smart_log_test() {
    echo ""
    echo "========== Test: Smart Log Query =========="
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  nvme smart-log /dev/nvmeX"
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  nvme intel smart-log-add /dev/nvmeX"

    local expected_fields=(
        "critical_warning"
        "temperature"
        "available_spare"
        "available_spare_threshold"
        "percentage_used"
        "data_units_read"
        "data_units_written"
        "host_read_commands"
        "host_write_commands"
        "controller_busy_time"
        "power_cycles"
        "power_on_hours"
        "unsafe_shutdowns"
        "media_errors"
        "num_err_log_entries"
    )

    for dev in "${NVME_DEVS[@]}"; do
        local dev_path="/dev/${dev}"
        local log_file="${LOG_DIR}/${dev}_smart_log.txt"

        if [ ! -b "$dev_path" ]; then
            echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path does not exist, skipping"
            TEST_RESULTS["${dev}_smart_log"]="SKIP"
            continue
        fi

        echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Querying Smart Log for $dev_path ..."
        echo "Command: nvme smart-log $dev_path" > "$log_file"
        echo "========================================" >> "$log_file"

        local smart_output
        smart_output=$(nvme smart-log "$dev_path" 2>&1)
        local smart_rc=$?
        echo "$smart_output" >> "$log_file"

        if [ $smart_rc -ne 0 ]; then
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Smart Log: FAIL (command returned error)"
            TEST_RESULTS["${dev}_smart_log"]="FAIL"
            OVERALL_PASS=false
        else
            local all_fields_found=true
            for field in "${expected_fields[@]}"; do
                if echo "$smart_output" | grep -qi "$field"; then
                    echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')    Field '$field': FOUND"
                else
                    echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')    Field '$field': MISSING"
                    all_fields_found=false
                fi
            done

            if $all_fields_found; then
                echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Smart Log: PASS (all expected fields found)"
                TEST_RESULTS["${dev}_smart_log"]="PASS"
            else
                echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Smart Log: FAIL (some fields missing)"
                TEST_RESULTS["${dev}_smart_log"]="FAIL"
                OVERALL_PASS=false
            fi
        fi

        # Intel Smart Log Add (仅 Intel SSD 支持，非 Intel 盘会跳过)
        echo ""
        echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Querying Intel Smart Log Add for $dev_path ..."
        local intel_log_file="${LOG_DIR}/${dev}_intel_smart_log_add.txt"
        echo "Command: nvme intel smart-log-add $dev_path" > "$intel_log_file"
        echo "========================================" >> "$intel_log_file"

        if nvme intel smart-log-add "$dev_path" >> "$intel_log_file" 2>&1; then
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Intel Smart Log Add: PASS (command succeeded)"
            TEST_RESULTS["${dev}_intel_smart"]="PASS"
        else
            echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Intel Smart Log Add: SKIP (not supported, non-Intel drive)"
            TEST_RESULTS["${dev}_intel_smart"]="SKIP"
        fi
    done
}

# ============================================================================
# 系统环境信息收集
# ============================================================================

collect_system_info() {
    echo ""
    echo "========== System Environment Info =========="
    local sys_log="${LOG_DIR}/system_info.txt"
    {
        echo "===== OS & Kernel Version ====="
        cat /etc/os-release 2>/dev/null || cat /etc/redhat-release 2>/dev/null || echo "Unknown OS"
        echo ""
        echo "===== Kernel Version ====="
        uname -a
        echo ""
        echo "===== NVMe Device List ====="
        nvme list 2>/dev/null || echo "nvme list failed"
        echo ""
        echo "===== NVMe CLI Version ====="
        nvme version 2>&1
    } > "$sys_log"
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  System info saved to: $sys_log"
}

# ============================================================================
# 结果汇总
# ============================================================================

generate_summary() {
    echo ""
    echo "========== Result Summary =========="

    {
        echo "===== NVMe Error Log & Smart Log Test Summary ====="
        echo "Execution time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "Server: $(hostname 2>/dev/null || echo 'unknown')"
        echo ""

        echo "--- Error Log Query (nvme error-log /dev/nvmeX) ---"
        for dev in "${NVME_DEVS[@]}"; do
            local result="${TEST_RESULTS["${dev}_error_log"]:-NOT_RUN}"
            echo "[Error Log] /dev/${dev}: ${result}"
        done

        echo ""
        echo "--- Smart Log Query (nvme smart-log /dev/nvmeX) ---"
        for dev in "${NVME_DEVS[@]}"; do
            local result="${TEST_RESULTS["${dev}_smart_log"]:-NOT_RUN}"
            echo "[Smart Log] /dev/${dev}: ${result}"
        done

        echo ""
        echo "--- Intel Smart Log Add (nvme intel smart-log-add /dev/nvmeX) ---"
        for dev in "${NVME_DEVS[@]}"; do
            local result="${TEST_RESULTS["${dev}_intel_smart"]:-NOT_RUN}"
            echo "[Intel Smart Log Add] /dev/${dev}: ${result}"
        done

        echo ""
        if $OVERALL_PASS; then
            echo "[OVERALL] PASS"
        else
            echo "[OVERALL] FAIL"
        fi

        echo ""
        echo "===== Log Files ====="
        ls -la "$LOG_DIR"/*.txt 2>/dev/null || echo "No log files found"
    } | tee -a "$RESULT_FILE"
}

# ============================================================================
# 主流程
# ============================================================================

main() {
    init_log_dir
    exec &> >(tee -a "$CONSOLE_LOG")

    echo "============================================================"
    echo "  NVMe Error Log & Smart Log Test"
    echo "  Start Time: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "============================================================"

    check_dependencies
    collect_system_info
    check_devices

    do_error_log_test
    do_smart_log_test

    generate_summary

    echo ""
    echo "============================================================"
    echo "  Test Completed: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "  Log Directory: $LOG_DIR"
    echo "  Result Summary: $RESULT_FILE"
    echo "  Console Output: $CONSOLE_LOG"
    echo "============================================================"

    if $OVERALL_PASS; then
        exit 0
    else
        exit 1
    fi
}

main "$@"
