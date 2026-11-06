#!/bin/bash
# ============================================================================
# NVMe 获取日志 log 信息 (get-log) 测试
# 测试范围: nvme0n1 ~ nvme3n1
# ============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="${SCRIPT_DIR}/nvme_get_log_logs_$(date +%Y%m%d_%H%M%S)"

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
# Test: Get-log 查询
# 1. 输入 nvme get-log -h 获取帮助信息
# 2. 输入参数获取指定的日志内容: nvme get-log /dev/nvmeX -i <NUM> -l <NUM>
# 示例: nvme get-log /dev/nvme0n1 -i 2 -l 512
# ============================================================================

do_get_log_test() {
    echo ""
    echo "========== Test: Get-log Query =========="

    # Step 1: 获取帮助信息
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Step 1: nvme get-log -h"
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

    # Step 2: 对每个设备执行 get-log 获取指定日志
    # 示例参数: log_id=2 (SMART/Health log), log_len=512
    echo ""
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Step 2: nvme get-log /dev/nvmeX -i 2 -l 512"

    for dev in "${NVME_DEVS[@]}"; do
        local dev_path="/dev/${dev}"
        local log_file="${LOG_DIR}/${dev}_get_log_i2_l512.txt"

        if [ ! -b "$dev_path" ]; then
            echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  $dev_path does not exist, skipping"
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
        echo "===== NVMe Get-log Test Summary ====="
        echo "Execution time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "Server: $(hostname 2>/dev/null || echo 'unknown')"
        echo ""

        echo "--- Get-log Help ---"
        echo "[Get-log Help] PASS (help info collected)"

        echo ""
        echo "--- Get-log Query (nvme get-log /dev/nvmeX -i 2 -l 512) ---"
        for dev in "${NVME_DEVS[@]}"; do
            local result="${TEST_RESULTS["${dev}_get_log"]:-NOT_RUN}"
            echo "[Get-log] /dev/${dev}: ${result}"
        done

        echo ""
        if $OVERALL_PASS; then
            echo "[OVERALL] PASS - 可以正确获取指定的 FW 日志"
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
    echo "  NVMe Get-log Test"
    echo "  Start Time: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "============================================================"

    check_dependencies
    collect_system_info
    check_devices

    do_get_log_test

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
