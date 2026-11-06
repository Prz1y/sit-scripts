#!/bin/bash
# ============================================================================
# NVMe 驱动卸载加载测试
# 测试: rmmod/modprobe -r nvme → modprobe nvme, 重复10次
# 测试范围: nvme0n1 ~ nvme3n1
# ============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="${SCRIPT_DIR}/nvme_driver_test_logs_$(date +%Y%m%d_%H%M%S)"

NVME_DEVS=("nvme0n1" "nvme1n1" "nvme2n1" "nvme3n1")
TOTAL_ROUNDS=10

CONSOLE_LOG="${LOG_DIR}/console_output.log"
RESULT_FILE="${LOG_DIR}/result_summary.log"
DMESG_BEFORE="${LOG_DIR}/dmesg_before.log"
DMESG_AFTER="${LOG_DIR}/dmesg_after.log"

declare -A ROUND_RESULTS
OVERALL_PASS=true

# ============================================================================
# 初始化
# ============================================================================

init_log_dir() {
    mkdir -p "$LOG_DIR"
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Log directory created: $LOG_DIR"
}

# ============================================================================
# 安全检查
# ============================================================================

safety_check() {
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Performing safety checks..."

    # 检查 root 权限
    if [ "$EUID" -ne 0 ]; then
        echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S')  This script must be run as root."
        exit 1
    fi

    # 检查系统盘不是 NVMe
    local root_disk
    root_disk=$(df / | tail -1 | awk '{print $1}')
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Root filesystem: $root_disk"
    if echo "$root_disk" | grep -qi "nvme"; then
        echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S')  Root filesystem is on NVMe. Aborting for safety."
        exit 1
    fi
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Root filesystem is NOT on NVMe. Safe to proceed."

    # 检查 nvme 驱动是否已加载
    if ! lsmod | grep -q "^nvme "; then
        echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  nvme module is not loaded. Will load it first."
        modprobe nvme || true
    fi
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Current NVMe modules:"
    lsmod | grep nvme | while read -r line; do echo "  $line"; done

    # 记录初始 NVMe 设备
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Current NVMe devices:"
    ls /dev/nvme* 2>/dev/null | while read -r dev; do echo "  $dev"; done

    # 收集测试前 dmesg
    dmesg > "$DMESG_BEFORE" 2>/dev/null || true
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  dmesg before test saved to: $DMESG_BEFORE"
}

# ============================================================================
# 系统环境信息收集
# ============================================================================

collect_system_info() {
    local sys_log="${LOG_DIR}/system_info.txt"
    {
        echo "===== OS & Kernel Version ====="
        cat /etc/os-release 2>/dev/null || cat /etc/redhat-release 2>/dev/null || echo "Unknown OS"
        echo ""
        echo "===== Kernel Version ====="
        uname -a
        echo ""
        echo "===== NVMe Device List (before test) ====="
        nvme list 2>/dev/null || echo "nvme list failed"
        echo ""
        echo "===== NVMe Kernel Modules ====="
        lsmod | grep nvme
        echo ""
        echo "===== Root Filesystem ====="
        df / | tail -1
        echo ""
        echo "===== nvme-cli Version ====="
        nvme version 2>&1
        echo ""
        echo "===== NVMe Driver Info ====="
        modinfo nvme 2>/dev/null || echo "modinfo nvme failed"
    } > "$sys_log"
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  System info saved to: $sys_log"
}

# ============================================================================
# 驱动卸载
# ============================================================================

do_unload() {
    local round=$1
    local round_log="${LOG_DIR}/round_${round}_detail.txt"

    {
        echo "========== Round ${round}: Unload NVMe Driver =========="
        echo "Time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo ""
        echo "--- Before Unload ---"
        echo "NVMe modules:"
        lsmod | grep nvme
        echo ""
        echo "NVMe devices:"
        ls /dev/nvme* 2>/dev/null || echo "(none)"
        echo ""

        # 执行卸载: modprobe -r nvme (SOP: [rmmod/modprobe -r] nvme)
        echo "--- Command: modprobe -r nvme ---"
        local unload_rc=0
        modprobe -r nvme 2>&1 || unload_rc=$?

        sleep 2

        echo ""
        echo "--- After Unload ---"
        echo "NVMe modules:"
        lsmod | grep nvme || echo "(none)"
        echo ""
        echo "NVMe devices:"
        ls /dev/nvme* 2>/dev/null || echo "(none)"
    } > "$round_log"

    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round}: modprobe -r nvme executed"

    # 验证: 驱动已卸载 + 无法识别 NVMe 盘 (预期结果A)
    local unload_pass=true

    if lsmod | grep -q "^nvme "; then
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} unload: FAIL (nvme module still loaded)"
        unload_pass=false
    else
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} unload: nvme module removed successfully"
    fi

    if ls /dev/nvme* &>/dev/null; then
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} unload: FAIL (NVMe devices still visible)"
        unload_pass=false
    else
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} unload: NVMe devices not visible (expected)"
    fi

    if $unload_pass; then
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} unload: PASS (unloaded, devices gone)"
        return 0
    else
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} unload: FAIL"
        return 1
    fi
}

# ============================================================================
# 驱动加载
# ============================================================================

do_load() {
    local round=$1
    local round_log="${LOG_DIR}/round_${round}_detail.txt"

    {
        echo ""
        echo "========== Round ${round}: Load NVMe Driver =========="
        echo "Time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo ""

        # 执行加载 (SOP: rmmod/modprobe -r nvme → 再加载)
        echo "--- Command: modprobe nvme ---"
        modprobe nvme 2>&1

        # 等待设备识别
        sleep 3

        echo ""
        echo "--- After Load ---"
        echo "NVMe modules:"
        lsmod | grep nvme
        echo ""
        echo "NVMe devices:"
        ls /dev/nvme* 2>/dev/null || echo "(none)"
    } >> "$round_log"

    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round}: modprobe nvme executed"

    # 验证: 驱动加载成功 + 可以识别 NVMe 盘 (预期结果B)
    local load_pass=true

    if ! lsmod | grep -q "^nvme "; then
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} load: FAIL (nvme module not loaded)"
        load_pass=false
    else
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} load: nvme module loaded successfully"
    fi

    # 检查目标设备是否恢复
    local all_devs_found=true
    for dev in "${NVME_DEVS[@]}"; do
        if [ -b "/dev/${dev}" ]; then
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} load: /dev/${dev} FOUND"
        else
            echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} load: /dev/${dev} MISSING"
            all_devs_found=false
        fi
    done

    if ! $all_devs_found; then
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} load: FAIL (some devices missing)"
        load_pass=false
    fi

    if $load_pass; then
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} load: PASS (driver loaded, all devices found)"
        return 0
    else
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  Round ${round} load: FAIL"
        return 1
    fi
}

# ============================================================================
# 主测试循环
# ============================================================================

run_test_rounds() {
    echo ""
    echo "========== Driver Unload/Load Test: ${TOTAL_ROUNDS} Rounds =========="
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Starting test rounds..."

    for round in $(seq 1 $TOTAL_ROUNDS); do
        echo ""
        echo "============================================================"
        echo "  Round ${round} / ${TOTAL_ROUNDS}"
        echo "============================================================"

        # Step 2: 卸载 NVMe 驱动
        local unload_ok=false
        if do_unload $round; then
            unload_ok=true
        fi

        # Step 3: 加载 NVMe 驱动
        local load_ok=false
        if do_load $round; then
            load_ok=true
        fi

        # 记录本轮结果
        if $unload_ok && $load_ok; then
            ROUND_RESULTS["round_${round}"]="PASS"
        else
            ROUND_RESULTS["round_${round}"]="FAIL"
            OVERALL_PASS=false
        fi
    done
}

# ============================================================================
# 测试后日志收集
# ============================================================================

collect_post_logs() {
    echo ""
    echo "========== Post-Test Log Collection =========="

    dmesg > "$DMESG_AFTER" 2>/dev/null || true
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  dmesg after test saved to: $DMESG_AFTER"

    # 检查 dmesg 差异中是否有异常
    local dmesg_diff="${LOG_DIR}/dmesg_diff.txt"
    diff "$DMESG_BEFORE" "$DMESG_AFTER" > "$dmesg_diff" 2>/dev/null || true

    local critical_count
    critical_count=$(grep -ciE "pcie.*error|aer|bad tlp|bad dllp|nvme.*timeout|i/o error|BUG|Call Trace" "$dmesg_diff" 2>/dev/null || echo "0")
    if [ "$critical_count" -gt 0 ]; then
        echo "[WARN] $(date '+%Y-%m-%d %H:%M:%S')  dmesg diff contains $critical_count potential issues. Check: $dmesg_diff"
    else
        echo "[CHECK] $(date '+%Y-%m-%d %H:%M:%S')  dmesg diff: clean (no PCIe/NVMe errors found)"
    fi

    # 最终设备状态
    echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S')  Final NVMe device status:"
    echo "  NVMe modules:"
    lsmod | grep nvme | while read -r line; do echo "    $line"; done
    echo "  NVMe devices:"
    ls /dev/nvme* 2>/dev/null | while read -r dev; do echo "    $dev"; done
}

# ============================================================================
# 结果汇总
# ============================================================================

generate_summary() {
    echo ""
    echo "========== Result Summary =========="

    {
        echo "===== NVMe Driver Unload/Load Test Summary ====="
        echo "Execution time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "Server: $(hostname 2>/dev/null || echo 'unknown')"
        echo "Total Rounds: ${TOTAL_ROUNDS}"
        echo ""

        echo "--- Per-Round Results ---"
        for round in $(seq 1 $TOTAL_ROUNDS); do
            local result="${ROUND_RESULTS["round_${round}"]:-NOT_RUN}"
            echo "[Round ${round}] ${result}"
        done

        echo ""
        local pass_count=0
        local fail_count=0
        for round in $(seq 1 $TOTAL_ROUNDS); do
            if [ "${ROUND_RESULTS["round_${round}"]:-NOT_RUN}" = "PASS" ]; then
                pass_count=$((pass_count + 1))
            else
                fail_count=$((fail_count + 1))
            fi
        done
        echo "Pass: ${pass_count} / ${TOTAL_ROUNDS}"
        echo "Fail: ${fail_count} / ${TOTAL_ROUNDS}"

        echo ""
        if $OVERALL_PASS; then
            echo "[OVERALL] PASS - 10轮卸载/加载全部成功"
        else
            echo "[OVERALL] FAIL"
        fi

        echo ""
        echo "===== Log Files ====="
        ls -la "$LOG_DIR"/*.log "$LOG_DIR"/*.txt 2>/dev/null || echo "No log files found"
    } | tee -a "$RESULT_FILE"
}

# ============================================================================
# 主流程
# ============================================================================

main() {
    init_log_dir
    exec &> >(tee -a "$CONSOLE_LOG")

    echo "============================================================"
    echo "  NVMe Driver Unload / Load Test"
    echo "  Test: modprobe -r nvme -> modprobe nvme, ${TOTAL_ROUNDS} rounds"
    echo "  Target: ${NVME_DEVS[*]}"
    echo "  Start Time: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "============================================================"

    safety_check
    collect_system_info

    run_test_rounds

    collect_post_logs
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
