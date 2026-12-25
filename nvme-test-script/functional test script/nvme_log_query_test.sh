#!/bin/bash
# ============================================================================
# NVMe Error Log / Smart Log / Get-log 信息收集功能测试脚本
# 测试范围: nvme0n1 ~ nvme3n1
# ============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="${SCRIPT_DIR}/nvme_log_query_logs_$(date +%Y%m%d_%H%M%S)"

# 被测 NVMe 设备列表
NVME_DEVS=("nvme0n1" "nvme1n1" "nvme2n1" "nvme3n1")

# 日志文件定义
CONSOLE_LOG="${LOG_DIR}/console_output.log"
RESULT_FILE="${LOG_DIR}/result_summary.log"

# 各设备各测试项的日志文件 (动态生成)
# ${LOG_DIR}/${dev}_error_log.txt
# ${LOG_DIR}/${dev}_smart_log.txt
# ${LOG_DIR}/${dev}_intel_smart_log_add.txt
# ${LOG_DIR}/${dev}_get_log_help.txt
# ${LOG_DIR}/${dev}_get_log_i2_l512.txt

# 全局测试结果追踪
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

    local all_found=true
    for dev in "${NVME_DEVS[@]}"; do
        local dev_path="/dev/${dev}"
        if [ -b "$dev_path" ]; then
            echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Device $dev_path: FOUND"
        else
            echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  Device $dev_path: NOT FOUND, will skip"
            all_found=false
        fi
    done

    if ! $all_found; then
        echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  Some devices are missing, tests for those devices will be skipped"
    fi
}

# ============================================================================
# Test 1: Error Log 查询
# ============================================================================

do_error_log_test() {
    echo ""
    echo "========== Test 1: NVMe Error Log Query =========="
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Starting Error Log query test..."

    for dev in "${NVME_DEVS[@]}"; do
        local dev_path="/dev/${dev}"
        local log_file="${LOG_DIR}/${dev}_error_log.txt"

        if [ ! -b "$dev_path" ]; then
            echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path does not exist, skipping Error Log test"
            TEST_RESULTS["${dev}_error_log"]="SKIP"
            continue
        fi

        echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Querying Error Log for $dev_path ..."
        echo "Command: nvme error-log $dev_path" > "$log_file"
        echo "========================================" >> "$log_file"

        if nvme error-log "$dev_path" >> "$log_file" 2>&1; then
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Error Log: PASS (command succeeded)"
            TEST_RESULTS["${dev}_error_log"]="PASS"

            # 检查是否有 Error Log 条目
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
# ============================================================================

do_smart_log_test() {
    echo ""
    echo "========== Test 2: NVMe Smart Log Query =========="
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Starting Smart Log query test..."

    # 预期 Smart Log 字段 (nvme-cli 输出使用下划线格式)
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
            echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path does not exist, skipping Smart Log test"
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
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Smart Log: PASS (command succeeded)"

            # 验证预期字段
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
                TEST_RESULTS["${dev}_smart_log"]="PASS"
            else
                echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Smart Log: FAIL (some expected fields missing)"
                TEST_RESULTS["${dev}_smart_log"]="FAIL"
                OVERALL_PASS=false
            fi
        fi

        # Intel Smart Log Add (仅 Intel SSD 支持)
        echo ""
        echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Querying Intel Smart Log Add for $dev_path ..."
        local intel_log_file="${LOG_DIR}/${dev}_intel_smart_log_add.txt"
        echo "Command: nvme intel smart-log-add $dev_path" > "$intel_log_file"
        echo "========================================" >> "$intel_log_file"

        if nvme intel smart-log-add "$dev_path" >> "$intel_log_file" 2>&1; then
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Intel Smart Log Add: PASS (command succeeded)"
            TEST_RESULTS["${dev}_intel_smart"]="PASS"
        else
            echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Intel Smart Log Add: not supported or failed (non-Intel drive or older FW)"
            TEST_RESULTS["${dev}_intel_smart"]="SKIP"
        fi
    done
}

# ============================================================================
# Test 3: Get-log 查询
# ============================================================================

do_get_log_test() {
    echo ""
    echo "========== Test 3: NVMe Get-log Query =========="
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Starting Get-log query test..."

    # 3.1 获取帮助信息
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Step 3.1: Get-log help info"
    local help_log="${LOG_DIR}/get_log_help.txt"
    echo "Command: nvme get-log -h" > "$help_log"
    echo "========================================" >> "$help_log"
    nvme get-log -h >> "$help_log" 2>&1 || nvme get-log --help >> "$help_log" 2>&1 || true
    if grep -qi "log-id\|log-len\|Usage\|usage" "$help_log" 2>/dev/null; then
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Get-log help: PASS"
    else
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Get-log help: FAIL (help content not found)"
        OVERALL_PASS=false
    fi

    # 3.2 对每个设备执行 get-log 获取指定日志 (示例: -i 2 -l 512)
    for dev in "${NVME_DEVS[@]}"; do
        local dev_path="/dev/${dev}"
        local log_file="${LOG_DIR}/${dev}_get_log_i2_l512.txt"

        if [ ! -b "$dev_path" ]; then
            echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path does not exist, skipping Get-log test"
            TEST_RESULTS["${dev}_get_log"]="SKIP"
            continue
        fi

        echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Querying Get-log for $dev_path (log_id=2, log_len=512) ..."
        echo "Command: nvme get-log $dev_path -i 2 -l 512" > "$log_file"
        echo "========================================" >> "$log_file"

        if nvme get-log "$dev_path" -i 2 -l 512 >> "$log_file" 2>&1; then
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Get-log (i=2, l=512): PASS (command succeeded)"
            TEST_RESULTS["${dev}_get_log"]="PASS"
        else
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path Get-log (i=2, l=512): FAIL (command returned error)"
            TEST_RESULTS["${dev}_get_log"]="FAIL"
            OVERALL_PASS=false
        fi
    done
}

# ============================================================================
# 系统环境信息收集
# ============================================================================

collect_system_info() {
    echo ""
    echo "========== System Environment Info =========="
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Collecting system environment information..."

    # OS 及内核版本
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
# 生成结果汇总
# ============================================================================

generate_summary() {
    echo ""
    echo "========== Result Summary =========="

    {
        echo "===== NVMe Log Query Test Summary ====="
        echo "Execution time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "Server: $(hostname 2>/dev/null || echo 'unknown')"
        echo ""

        echo "--- Test 1: Error Log Query ---"
        for dev in "${NVME_DEVS[@]}"; do
            local result="${TEST_RESULTS["${dev}_error_log"]:-NOT_RUN}"
            echo "[Test 1 - Error Log] /dev/${dev}: ${result}"
        done

        echo ""
        echo "--- Test 2: Smart Log Query ---"
        for dev in "${NVME_DEVS[@]}"; do
            local result="${TEST_RESULTS["${dev}_smart_log"]:-NOT_RUN}"
            echo "[Test 2 - Smart Log] /dev/${dev}: ${result}"
            local intel_result="${TEST_RESULTS["${dev}_intel_smart"]:-NOT_RUN}"
            echo "[Test 2 - Intel Smart Log Add] /dev/${dev}: ${intel_result}"
        done

        echo ""
        echo "--- Test 3: Get-log Query ---"
        for dev in "${NVME_DEVS[@]}"; do
            local result="${TEST_RESULTS["${dev}_get_log"]:-NOT_RUN}"
            echo "[Test 3 - Get-log] /dev/${dev}: ${result}"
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

    # 重定向控制台输出到文件
    exec &> >(tee -a "$CONSOLE_LOG")

    echo "============================================================"
    echo "  NVMe Error Log / Smart Log / Get-log Test Script"
    echo "  Start Time: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "============================================================"

    check_dependencies
    collect_system_info
    check_devices

    # 执行测试
    do_error_log_test
    do_smart_log_test
    do_get_log_test

    # 生成汇总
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
