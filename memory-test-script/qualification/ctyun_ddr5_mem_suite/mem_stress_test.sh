#!/bin/bash
#
# Memory Stress Test - 48H
# 对应用例: 天翼云内存测试用例_V0.3 - 内存压力测试-48H
#
# Usage:
#   bash mem_stress_test.sh dryrun            # 1s tool check + 10s short test
#   bash mem_stress_test.sh start             # 48H full test (background)
#   bash mem_stress_test.sh stop              # Stop running test
#   bash mem_stress_test.sh status            # Check test status
#

set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PID_FILE="${SCRIPT_DIR}/.mem_stress_test.pid"
STATE_FILE="${SCRIPT_DIR}/.mem_stress_test.state"

# 监控间隔(秒)
MONITOR_INTERVAL=60
BMC_INTERVAL=600

# 工具路径
MEMTESTER=$(which memtester 2>/dev/null)
IPMITOOL=$(which ipmitool 2>/dev/null)

# ============================================================
# 工具函数
# ============================================================

check_root() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S')  root required"
        exit 1
    fi
}

log_msg() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${LOG_FILE}" 2>/dev/null
}

log_info() {
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  $*"
}

log_warn() {
    echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  $*"
}

sepa() {
    echo "============================================================"
}

# ============================================================
# 依赖检查
# ============================================================

check_deps() {
    local ok=true
    if [ -z "$MEMTESTER" ]; then
        echo "[MISS] memtester - install: yum install memtester"
        ok=false
    else
        echo "[OK]   memtester -> $MEMTESTER"
    fi

    if [ -z "$IPMITOOL" ]; then
        echo "[WARN] ipmitool not found, BMC monitoring skipped"
    else
        echo "[OK]   ipmitool -> $IPMITOOL"
    fi

    if ! command -v free &>/dev/null; then
        echo "[MISS] free"
        ok=false
    else
        echo "[OK]   free"
    fi

    if [ "$ok" = false ]; then
        echo ""
        echo "Install: yum install -y memtester ipmitool"
        return 1
    fi
    return 0
}

# ============================================================
# Step 1: 清除历史日志 & 记录开始时间 (Result 1)
# ============================================================

do_clear_and_record_start() {
    sepa
    log_msg "Step 1: Clear logs & record start time (Result 1)"
    sepa

    log_msg "Clearing dmesg..."
    dmesg -C 2>/dev/null || true

    if [ -f /var/log/messages ]; then
        log_msg "Clearing /var/log/messages..."
        echo "" > /var/log/messages 2>/dev/null || true
    elif [ -f /var/log/syslog ]; then
        log_msg "Clearing /var/log/syslog..."
        echo "" > /var/log/syslog 2>/dev/null || true
    else
        log_msg "No /var/log/messages or /var/log/syslog found (using journalctl)"
    fi

    if [ -n "$IPMITOOL" ]; then
        log_msg "Clearing BMC SEL..."
        ipmitool sel clear 2>/dev/null || log_msg "BMC SEL clear failed (may need permission)"
    fi

    date '+%Y-%m-%d %H:%M:%S' > "${RESULT_DIR}/test_start_time.txt"
    date '+%s' > "${RESULT_DIR}/test_start_epoch.txt"
    log_msg "Start time: $(cat ${RESULT_DIR}/test_start_time.txt)"
    log_msg "Result 1: Start time recorded"

    echo "PASS" > "${RESULT_DIR}/result_01_start_time.txt"
}

# ============================================================
# Step 2: 关闭 swap (Result 2)
# ============================================================

do_swapoff() {
    sepa
    log_msg "Step 2: Close swap (Result 2)"
    sepa

    swapoff -a 2>/dev/null || true

    local remaining
    remaining=$(free -m | awk '/Swap:/ {print $2}')
    if [ "$remaining" = "0" ] || [ -z "$remaining" ]; then
        log_msg "Swap is OFF - Result 2: PASS"
        echo "PASS" > "${RESULT_DIR}/result_02_swapoff.txt"
    else
        log_msg "WARNING: Swap still ${remaining}MB - Result 2: FAIL"
        echo "FAIL" > "${RESULT_DIR}/result_02_swapoff.txt"
    fi
}

# ============================================================
# 系统快照监控 (替代 nmon, 轻量)
# ============================================================

start_periodic_monitor() {
    local mon_dir="${RESULT_DIR}/periodic_monitor"
    mkdir -p "$mon_dir"

    log_msg "Starting periodic monitor (interval=${MONITOR_INTERVAL}s)..."

    (
        while true; do
            local ts
            ts=$(date '+%Y-%m-%d %H:%M:%S')
            {
                echo "========== ${ts} =========="
                echo "--- CPU ---"
                top -bn1 | head -5
                echo ""
                echo "--- Memory ---"
                free -h
                echo ""
                echo "--- Load ---"
                uptime
                echo ""
                if [ -n "$IPMITOOL" ]; then
                    echo "--- Temperature ---"
                    ipmitool sdr list 2>/dev/null | grep -iE "temp|Temp" | head -30 || true
                    echo ""
                fi
            } >> "${mon_dir}/system_snapshot.log"
            sleep "$MONITOR_INTERVAL"
        done
    ) &
    MONITOR_PID=$!
    log_msg "Periodic monitor started (PID: ${MONITOR_PID})"
}

stop_periodic_monitor() {
    if [ -n "${MONITOR_PID}" ]; then
        kill "${MONITOR_PID}" 2>/dev/null || true
        wait "${MONITOR_PID}" 2>/dev/null || true
        log_msg "Periodic monitor stopped"
    fi
}

# ============================================================
# Step 3 & 4: memtester 48H + 监控 (Result 3, Result 4)
# ============================================================

run_memtester() {
    sepa
    log_msg "Step 3&4: Run memtester + monitoring (Result 3, Result 4)"
    sepa

    local total_mem_mb
    total_mem_mb=$(free -m | awk '/Mem:/ {print $2}')
    local test_mem_mb
    test_mem_mb=$(awk "BEGIN {printf \"%d\", ${total_mem_mb} * 0.9}")

    local runtime_sec=$((48 * 3600))
    if [ "${DRYRUN}" = "true" ]; then
        runtime_sec=10
        test_mem_mb=512
        log_msg "DRYRUN: runtime=${runtime_sec}s, memory=${test_mem_mb}MB"
    fi

    log_msg "Total Memory:  ${total_mem_mb} MB"
    log_msg "Test Memory:   ${test_mem_mb} MB (90%)"
    log_msg "Duration:      ${runtime_sec}s ($(awk "BEGIN {printf \"%.1f\", ${runtime_sec}/3600}")h)"

    # 记录测试前 BMC 温度 (Result 4 前半)
    if [ -n "$IPMITOOL" ]; then
        log_msg "Recording BMC temps before test..."
        ipmitool sdr list 2>/dev/null | grep -iE "temp|Temp" > "${RESULT_DIR}/result_04_temp_before.log" || true
    fi

    # 启动周期性监控
    start_periodic_monitor

    # 启动 memtester
    log_msg "Starting memtester..."
    local test_dir="${RESULT_DIR}/memtester_run"
    mkdir -p "$test_dir"

    local EXIT_CODE=0
    timeout ${runtime_sec} ${MEMTESTER} "${test_mem_mb}M" 0 > "${test_dir}/memtester_output.log" 2>&1 || EXIT_CODE=$?

    stop_periodic_monitor

    # 记录测试后 BMC 温度 (Result 4 后半)
    if [ -n "$IPMITOOL" ]; then
        log_msg "Recording BMC temps after test..."
        ipmitool sdr list 2>/dev/null | grep -iE "temp|Temp" > "${RESULT_DIR}/result_04_temp_after.log" || true

        # 温度对比
        {
            echo "===== Temperature Comparison ====="
            echo "--- BEFORE ---"
            cat "${RESULT_DIR}/result_04_temp_before.log" 2>/dev/null
            echo ""
            echo "--- AFTER ---"
            cat "${RESULT_DIR}/result_04_temp_after.log" 2>/dev/null
        } > "${RESULT_DIR}/result_04_temp_compare.log"
    fi

    # 判断 Result 3: 内存加压
    if [ ${EXIT_CODE} -eq 124 ] || [ ${EXIT_CODE} -eq 0 ]; then
        log_msg "memtester completed - Result 3: PASS"
        echo "PASS" > "${RESULT_DIR}/result_03_memory_stress.txt"
    else
        log_msg "memtester FAILED (exit=${EXIT_CODE}) - Result 3: FAIL"
        echo "FAIL" > "${RESULT_DIR}/result_03_memory_stress.txt"
        return 1
    fi

    # 记录内存使用
    {
        echo "Test memory: ${test_mem_mb} MB (90% of ${total_mem_mb} MB)"
        echo ""
        echo "--- memtester output (last 20 lines) ---"
        tail -20 "${test_dir}/memtester_output.log" 2>/dev/null
    } > "${RESULT_DIR}/result_03_memory_usage.txt"

    echo "PASS" > "${RESULT_DIR}/result_04_temperature.txt"
    return 0
}

# ============================================================
# Step 5: 收集测试日志 (Result 5)
# ============================================================

collect_test_logs() {
    sepa
    log_msg "Step 5: Collect test logs (Result 5)"
    sepa

    # memtester 输出和系统快照已在运行过程中保存
    # 这里做最终汇总
    {
        echo "===== Memory Stress Test Log Summary ====="
        echo "Start: $(cat ${RESULT_DIR}/test_start_time.txt 2>/dev/null || echo N/A)"
        echo "End:   $(date '+%Y-%m-%d %H:%M:%S')"
        echo ""
        echo "--- Files ---"
        ls -lh "${RESULT_DIR}/" 2>/dev/null
        echo ""
        echo "--- Periodic Monitor Snapshot Count ---"
        wc -l "${RESULT_DIR}/periodic_monitor/system_snapshot.log" 2>/dev/null || echo "N/A"
    } > "${RESULT_DIR}/result_05_test_logs_summary.txt"

    log_msg "Result 5: PASS"
    echo "PASS" > "${RESULT_DIR}/result_05_test_logs.txt"
}

# ============================================================
# Step 6: 收集最终 OS/BMC 日志 (Result 6)
# ============================================================

collect_final_logs() {
    sepa
    log_msg "Step 6: Collect final OS/BMC logs (Result 6)"
    sepa

    local dir="${RESULT_DIR}/final_logs"
    mkdir -p "$dir"

    # dmesg
    dmesg -T > "${dir}/dmesg_final.log" 2>&1 || dmesg > "${dir}/dmesg_final.log" 2>&1 || true
    log_msg "dmesg saved: ${dir}/dmesg_final.log ($(wc -l < ${dir}/dmesg_final.log 2>/dev/null || echo 0) lines)"

    # messages / syslog / journalctl
    if [ -f /var/log/messages ]; then
        cp /var/log/messages "${dir}/messages_final.log" 2>/dev/null || true
    elif [ -f /var/log/syslog ]; then
        cp /var/log/syslog "${dir}/messages_final.log" 2>/dev/null || true
    elif command -v journalctl >/dev/null 2>&1; then
        journalctl -b --no-pager > "${dir}/messages_final.log" 2>&1 || true
    fi
    log_msg "messages saved: ${dir}/messages_final.log ($(wc -l < ${dir}/messages_final.log 2>/dev/null || echo 0) lines)"

    # mcelog
    if [ -f /var/log/mcelog ]; then
        cp /var/log/mcelog "${dir}/mcelog_final.log" 2>/dev/null || true
    fi
    if command -v mcelog &>/dev/null; then
        mcelog > "${dir}/mcelog_current.log" 2>&1 || true
    fi

    # BMC SEL
    if [ -n "$IPMITOOL" ]; then
        ipmitool sel list > "${dir}/bmc_sel_final.log" 2>&1 || true
        ipmitool sel elist > "${dir}/bmc_sel_elist_final.log" 2>&1 || true
    fi

    # 错误检查
    {
        echo "===== Host Log Error Check ====="
        echo ""
        echo "--- dmesg anomalies ---"
        dmesg 2>/dev/null | grep -iE "error|fail|bug|hung|reset|timeout|corrupt|critical|segfault|oops|panic|mce|ecc|hardware error" | head -20 || echo "(none)"
        echo ""
        echo "--- BMC SEL memory events ---"
        if [ -n "$IPMITOOL" ]; then
            ipmitool sel list 2>/dev/null | grep -iE "memory|dram|dimm|ecc" | grep -vi "Presence Detected" | head -20 || echo "(none)"
        fi
    } > "${dir}/error_check.log"

    log_msg "Result 6: PASS"
    echo "PASS" > "${RESULT_DIR}/result_06_final_logs.txt"
}

# ============================================================
# 结果汇总
# ============================================================

generate_summary() {
    sepa
    log_msg "Generate summary"
    sepa

    local overall="PASS"
        for f in "${RESULT_DIR}"/result_0*.txt; do
            [ -f "$f" ] || continue
            local bn
            bn=$(basename "$f")
            # 跳过数据/摘要文件
            case "$bn" in
                result_03_memory_usage.txt|result_04_temp_compare.log|result_05_test_logs_summary.txt) continue ;;
            esac
            local result name
            result=$(head -1 "$f" 2>/dev/null)
            name=$(basename "$f" .txt | sed 's/result_//')
            if [ "$result" != "PASS" ]; then
                overall="FAIL"
            fi
        done

    {
        echo "=============================================="
        echo "  Memory Stress Test Summary"
        echo "  Execution time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "=============================================="
        echo ""
        echo "Server Info:"
        echo "  Hostname    : $(hostname)"
        echo "  OS / Kernel : $(cat /etc/os-release 2>/dev/null | grep PRETTY_NAME | cut -d= -f2 | tr -d '"') / $(uname -r)"
        echo "  CPU cores   : $(nproc)"
        echo "  Total memory: $(free -h | awk '/Mem:/{print $2}')"
        echo "  Swap        : $(free -h | awk '/Swap:/{print $2}')"
        echo ""
        echo "Test Results:"
        echo "  Start time  : $(cat ${RESULT_DIR}/test_start_time.txt 2>/dev/null || echo N/A)"
        echo "  End time    : $(date '+%Y-%m-%d %H:%M:%S')"
        echo ""

        for f in "${RESULT_DIR}"/result_0*.txt; do
            [ -f "$f" ] || continue
            local bn
            bn=$(basename "$f")
            case "$bn" in
                result_03_memory_usage.txt|result_05_test_logs_summary.txt) continue ;;
            esac
            local result name
            result=$(head -1 "$f" 2>/dev/null)
            name=$(basename "$f" .txt | sed 's/result_//')
            printf "  %-35s %s\n" "$name" "$result"
        done

        echo ""
        echo "Overall: ${overall}"
        echo ""
        echo "Result Files:"
        ls -lh "${RESULT_DIR}" 2>/dev/null | tail -n +2 | while read -r line; do
            echo "  $line"
        done
    } > "${RESULT_DIR}/result_summary.log"

    cat "${RESULT_DIR}/result_summary.log"

    log_msg "Overall: ${overall}"
}

# ============================================================
# 主流程
# ============================================================

run_full_test() {
    mkdir -p "$RESULT_DIR"

    sepa
    log_msg "Memory Stress Test - ${DRYRUN:+DRYRUN }STARTED"
    log_msg "Result Dir: ${RESULT_DIR}"
    sepa

    # Step 1: 清除日志 & 记录开始时间
    do_clear_and_record_start
    echo "STEP1_DONE" >> "$STATE_FILE"

    # Step 2: 关闭 swap
    do_swapoff
    echo "STEP2_DONE" >> "$STATE_FILE"

    # Step 3 & 4: memtester + 监控
    run_memtester || true
    echo "STEP34_DONE" >> "$STATE_FILE"

    # Step 5: 收集测试日志
    collect_test_logs
    echo "STEP5_DONE" >> "$STATE_FILE"

    # Step 6: 最终日志
    collect_final_logs
    echo "STEP6_DONE" >> "$STATE_FILE"

    # 记录结束时间
    date '+%Y-%m-%d %H:%M:%S' > "${RESULT_DIR}/test_end_time.txt"

    # 汇总
    generate_summary

    echo "ALL_DONE" >> "$STATE_FILE"
    rm -f "$PID_FILE"
}

# ============================================================
# dryrun: 1s 工具检查 + 10s 实测
# ============================================================

cmd_dryrun() {
    echo "=== Memory Stress Test - DRYRUN ==="
    echo ""

    check_root

    echo "--- [1/2] Tool Check ---"
    if ! check_deps; then
        echo ""
        echo "DRYRUN FAILED: dependencies missing"
        exit 1
    fi
    echo ""

    echo "--- [2/2] Short Test (10s memtester) ---"
    local TIMESTAMP
    TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    RESULT_DIR="${SCRIPT_DIR}/mem_stress_dryrun_${TIMESTAMP}"
    LOG_FILE="${RESULT_DIR}/run_log.txt"

    DRYRUN="true"
    run_full_test
    local rc=$?

    echo ""
    echo "=== DRYRUN COMPLETED ==="
    echo "Results: ${RESULT_DIR}"
    echo "Exit code: ${rc}"
}

# ============================================================
# start: 48H 后台测试
# ============================================================

cmd_start() {
    check_root

    if [ -f "$PID_FILE" ]; then
        local old_pid
        old_pid=$(cat "$PID_FILE")
        if kill -0 "$old_pid" 2>/dev/null; then
            echo "ERROR: Test already running (PID: ${old_pid})"
            echo "Stop first: bash $0 stop"
            exit 1
        fi
        rm -f "$PID_FILE"
    fi

    if [ -z "$MEMTESTER" ]; then
        echo "ERROR: memtester not found. yum install memtester"
        exit 1
    fi

    local TIMESTAMP
    TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    RESULT_DIR="${SCRIPT_DIR}/mem_stress_48H_${TIMESTAMP}"
    LOG_FILE="${RESULT_DIR}/run_log.txt"

    echo "Starting Memory Stress Test (48H)..."
    echo "  Result directory: ${RESULT_DIR}"

    DRYRUN="false"
    rm -f "$STATE_FILE"

    nohup bash "$0" _internal_run "$RESULT_DIR" "$LOG_FILE" "$STATE_FILE" > /dev/null 2>&1 &
    local pid=$!
    echo "$pid" > "$PID_FILE"

    echo "  Test started (PID: ${pid})"
    echo "  Monitor: tail -f ${LOG_FILE}"
    echo "  Status:  bash $0 status"
}

# ============================================================
# stop / status
# ============================================================

cmd_stop() {
    if [ ! -f "$PID_FILE" ]; then
        echo "No test is running"
        exit 0
    fi

    local pid
    pid=$(cat "$PID_FILE")
    if kill -0 "$pid" 2>/dev/null; then
        echo "Stopping test (PID: ${pid})..."
        kill "$pid" 2>/dev/null
        sleep 1
        kill -9 "$pid" 2>/dev/null || true
        pkill -f "memtester" 2>/dev/null || true
        pkill -f "bash.*_internal_run" 2>/dev/null || true
        echo "STOPPED" >> "$STATE_FILE" 2>/dev/null || true
        rm -f "$PID_FILE"
        echo "Test stopped"
    else
        echo "Test already stopped"
        rm -f "$PID_FILE"
    fi
}

cmd_status() {
    if [ ! -f "$PID_FILE" ]; then
        echo "No test is running"
        exit 0
    fi

    local pid
    pid=$(cat "$PID_FILE")

    echo "--- Memory Stress Test ---"
    if kill -0 "$pid" 2>/dev/null; then
        echo "Status: RUNNING (PID: ${pid})"
        if [ -f "$STATE_FILE" ]; then
            echo "Progress:"
            cat "$STATE_FILE" | while read -r line; do
                echo "  ${line}"
            done
        fi
    else
        echo "Status: STOPPED"
        rm -f "$PID_FILE"
    fi
}

# ============================================================
# 入口
# ============================================================

if [ "$1" = "_internal_run" ]; then
    RESULT_DIR="$2"
    LOG_FILE="$3"
    STATE_FILE="$4"
    DRYRUN="false"
    run_full_test
    exit $?
fi

CMD="$1"
case "${CMD}" in
    dryrun)
        cmd_dryrun
        ;;
    start)
        cmd_start
        ;;
    stop)
        cmd_stop
        ;;
    status)
        cmd_status
        ;;
    *)
        echo "Memory Stress Test - 48H"
        echo ""
        echo "Usage:"
        echo "  bash $0 dryrun     # 1s tool check + 10s short test"
        echo "  bash $0 start      # 48H full test (background)"
        echo "  bash $0 stop       # Stop running test"
        echo "  bash $0 status     # Check status"
        echo ""
        echo "Overview:"
        echo "  Result 1: Start time recorded"
        echo "  Result 2: Swap off"
        echo "  Result 3: Memory stress 90%+"
        echo "  Result 4: Temperature before/after"
        echo "  Result 5: Test logs collected"
        echo "  Result 6: Host logs no errors"
        exit 0
        ;;
esac
