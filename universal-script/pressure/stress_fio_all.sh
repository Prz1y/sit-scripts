#!/bin/bash
# ==============================================================================
# CPU/内存/NVMe 全盘压力测试脚本
# 功能: 使用 stress/stress-ng 压满 CPU 和内存，fio 压满所有 NVMe 硬盘
# 用法: ./stress_fio_all.sh {start|stop|status|dryrun}
# ==============================================================================

set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
LOG_DIR="${SCRIPT_DIR}/stress_fio_logs_${TIMESTAMP}"
PID_FILE="${SCRIPT_DIR}/.stress_fio.pid"
STATE_FILE="${SCRIPT_DIR}/.stress_fio.state"
LOCK_FILE="${SCRIPT_DIR}/.stress_fio.lock"
OUTPUT_BASE="${LOG_DIR}"

# ---- 日志函数 ----
_log()  {
    if [ -d "${OUTPUT_BASE}" ]; then
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${OUTPUT_BASE}/test.log"
    else
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
    fi
}
_err()  {
    if [ -d "${OUTPUT_BASE}" ]; then
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] [ERROR] $*" | tee -a "${OUTPUT_BASE}/test.log" >&2
    else
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] [ERROR] $*" >&2
    fi
}

# ---- 清理函数 ----
_cleanup() {
    _log "Cleaning up test processes..."
    if [ -f "${PID_FILE}" ]; then
        while read -r _pid; do
            [ -n "$_pid" ] && kill -TERM "$_pid" 2>/dev/null
        done < "${PID_FILE}"
        rm -f "${PID_FILE}"
    fi
    # 确保杀掉残留 stress/fio 进程
    pkill -9 stress-ng 2>/dev/null || true
    pkill -9 stress    2>/dev/null || true
    pkill -9 fio       2>/dev/null || true
    rm -f "${LOCK_FILE}"
    rm -f "${STATE_FILE}"
}

_trap_cleanup() {
    _log "Signal received, stopping tests..."
    _cleanup
    _log "Test interrupted."
    exit 1
}

trap _trap_cleanup INT TERM HUP

# ---- 检查 root 权限 ----
check_root() {
    if [ "$(id -u)" -ne 0 ]; then
        _err "需要 root 权限执行此脚本"
        exit 1
    fi
}

# ---- 检查依赖 ----
check_dependencies() {
    _log "Checking required tools..."
    local missing=""

    # 检查 stress 工具 (优先 stress-ng, 回退 stress)
    if command -v stress-ng &>/dev/null; then
        STRESS_CMD="stress-ng"
        STRESS_CPU_FLAG="-c"
        STRESS_MEM_FLAG="-m 1 --vm-bytes"
        STRESS_KEEP_FLAG="--vm-keep"
        STRESS_TIMEOUT_FLAG="--timeout"
        STRESS_LOG_FLAG="--log-file"
        STRESS_METRICS_FLAG="--metrics-brief"
    elif command -v stress &>/dev/null; then
        STRESS_CMD="stress"
        STRESS_CPU_FLAG="--cpu"
        STRESS_MEM_FLAG="--vm 1 --vm-bytes"
        STRESS_KEEP_FLAG="--vm-keep"
        STRESS_TIMEOUT_FLAG="--timeout"
        STRESS_LOG_FLAG="-v"
        STRESS_METRICS_FLAG=""
    else
        missing="${missing} stress/stress-ng"
    fi

    if ! command -v fio &>/dev/null; then
        missing="${missing} fio"
    fi

    if [ -n "$missing" ]; then
        _err "Missing tools:${missing}"
        _err "Install: yum install -y stress-ng fio"
        exit 1
    fi

    _log "Stress tool: ${STRESS_CMD}"
    _log "fio: $(command -v fio)"

    if ! command -v nvme &>/dev/null; then
        _log "nvme-cli not found, NVMe info collection will be skipped"
    fi

    _log "All required tools available."
}

# ---- 初始化 ----
init_log_dir() {
    mkdir -p "${OUTPUT_BASE}"
    exec &> >(tee -a "${OUTPUT_BASE}/console_output.log")
    _log "Log directory: ${OUTPUT_BASE}"
}

# ---- 获取 NVMe 设备列表 ----
get_nvme_devices() {
    local nvme_devices=()

    # 方法1: 通过 /sys/class/nvme
    if [ -d /sys/class/nvme ]; then
        for ctrl in /sys/class/nvme/nvme*; do
            [ -d "$ctrl" ] || continue
            local cname=$(basename "$ctrl")
            for ns in "${ctrl}/${cname}"n*; do
                [ -b "/dev/$(basename "$ns")" ] && nvme_devices+=("$(basename "$ns")")
            done
        done
    fi

    # 方法2: lsblk
    if [ ${#nvme_devices[@]} -eq 0 ]; then
        while IFS= read -r line; do
            [[ "$line" == nvme* ]] && nvme_devices+=("$line")
        done < <(lsblk -d -n -o NAME 2>/dev/null | grep -E '^nvme')
    fi

    # 方法3: 直接 glob
    if [ ${#nvme_devices[@]} -eq 0 ]; then
        for dev in /dev/nvme*n1; do
            [ -b "$dev" ] && nvme_devices+=("$(basename "$dev")")
        done
    fi

    echo "${nvme_devices[@]}"
}

# ---- 收集测试前信息 ----
collect_pre_info() {
    _log "Collecting pre-test system info..."

    {
        echo "=== CPU ==="
        lscpu 2>/dev/null
        echo ""
        echo "=== CPU Cores ==="
        nproc
    } > "${OUTPUT_BASE}/cpu_info.log" 2>&1

    {
        echo "=== Memory ==="
        free -h
        echo ""
        echo "=== /proc/meminfo ==="
        cat /proc/meminfo
    } > "${OUTPUT_BASE}/memory_info.log" 2>&1

    {
        lsblk -o NAME,TYPE,SIZE,MODEL,TRAN 2>/dev/null
    } > "${OUTPUT_BASE}/disk_info.log" 2>&1

    # NVMe 设备信息
    if command -v nvme &>/dev/null; then
        for dev in $(get_nvme_devices); do
            {
                echo "=== /dev/${dev} id-ctrl ==="
                nvme id-ctrl "/dev/${dev}" 2>/dev/null || echo "unavailable"
                echo ""
                echo "=== /dev/${dev} smart-log ==="
                nvme smart-log "/dev/${dev}" 2>/dev/null || echo "unavailable"
            } > "${OUTPUT_BASE}/nvme_${dev}_info.log" 2>&1
        done
    fi

    # 清除 dmesg 以便测试后对比
    dmesg -C 2>/dev/null || true
    dmesg > "${OUTPUT_BASE}/dmesg_before.log" 2>/dev/null || true

    _log "Pre-test info collected."
}

# ---- stress 压力 (后台) ----
start_stress() {
    _log "Starting CPU/memory stress..."
    local cpu_cores=$(nproc)

    if [ "${STRESS_CMD}" = "stress-ng" ]; then
        nohup stress-ng \
            -c "${cpu_cores}" \
            -m 1 --vm-bytes "90%" --vm-keep \
            --timeout 0 \
            --metrics-brief \
            --log-file "${OUTPUT_BASE}/stress_ng.log" \
            > "${OUTPUT_BASE}/stress_stdout.log" 2>&1 &
        local spid=$!
    else
        # stress 工具的 memory 参数需要 MB
        local mem_total_kb=$(grep MemTotal /proc/meminfo | awk '{print $2}')
        local stress_mem_mb=$(( mem_total_kb * 90 / 100 / 1024 ))
        nohup stress \
            --cpu "${cpu_cores}" \
            --vm 1 --vm-bytes "${stress_mem_mb}M" --vm-keep \
            -v \
            > "${OUTPUT_BASE}/stress.log" 2>&1 &
        local spid=$!
    fi

    echo "stress:${spid}" >> "${PID_FILE}"
    _log "Stress started, PID: ${spid}"
    sleep 2

    if kill -0 "${spid}" 2>/dev/null; then
        _log "Stress running ok"
    else
        _err "Stress failed to start"
        return 1
    fi
}

# ---- fio 压力 (后台, 所有 NVMe) ----
start_fio_all() {
    _log "Starting FIO on all NVMe devices..."
    local nvme_devices=($(get_nvme_devices))

    if [ ${#nvme_devices[@]} -eq 0 ]; then
        _log "No NVMe devices found, skipping disk stress"
        return 0
    fi

    _log "Found ${#nvme_devices[@]} NVMe device(s): ${nvme_devices[*]}"

    for dev in "${nvme_devices[@]}"; do
        _log "Starting fio on /dev/${dev}..."

        nohup fio \
            --name="stress_${dev}" \
            --filename="/dev/${dev}" \
            --rw=randrw \
            --rwmixread=70 \
            --bs=4k \
            --numjobs=4 \
            --iodepth=32 \
            --ioengine=libaio \
            --direct=1 \
            --time_based \
            --runtime=0 \
            --size=100% \
            --group_reporting \
            --output="${OUTPUT_BASE}/fio_${dev}.log" \
            > "${OUTPUT_BASE}/fio_${dev}_stdout.log" 2>&1 &

        local fpid=$!
        echo "fio_${dev}:${fpid}" >> "${PID_FILE}"
        _log "  /dev/${dev}: PID=${fpid}"
        sleep 1
        kill -0 "${fpid}" 2>/dev/null || _log "  WARN: fio on /dev/${dev} may have failed to start"
    done
}

# ---- 启动测试 ----
do_start() {
    # 防重入
    if [ -f "${LOCK_FILE}" ]; then
        _err "Test already running? Remove ${LOCK_FILE} to force restart."
        exit 1
    fi
    touch "${LOCK_FILE}"

    check_root
    check_dependencies
    init_log_dir

    _log "=========================================="
    _log "CPU/Memory/NVMe Full Stress Test - START"
    _log "=========================================="
    echo "$(date '+%Y-%m-%d %H:%M:%S')" > "${OUTPUT_BASE}/test_start_time.log"

    collect_pre_info
    start_stress || _log "WARNING: CPU/memory stress failed to start, continuing with disk stress only"
    start_fio_all || _log "WARNING: NVMe fio stress failed to start"

    echo "RUNNING" > "${STATE_FILE}"
    echo "LOG_DIR=${OUTPUT_BASE}" > "${STATE_FILE}.dir"

    _log "=========================================="
    _log "Stress test started - all workloads running"
    _log "Log dir: ${OUTPUT_BASE}"
    _log "Check status: $0 status"
    _log "Stop test:    $0 stop"
    _log "=========================================="
}

# ---- 停止测试 ----
do_stop() {
    _log "=========================================="
    _log "Stopping stress test..."
    _log "=========================================="

    _cleanup

    echo "$(date '+%Y-%m-%d %H:%M:%S')" > "${OUTPUT_BASE}/test_end_time.log"

    # 收集测试后信息
    collect_post_info

    _log "=========================================="
    _log "Stress test stopped"
    _log "Log dir: ${OUTPUT_BASE}"
    _log "=========================================="
}

# ---- 收集测试后信息 ----
collect_post_info() {
    _log "Collecting post-test info..."

    {
        echo "=== uptime ==="
        uptime
        echo ""
        echo "=== memory ==="
        free -h
    } > "${OUTPUT_BASE}/system_load_after.log" 2>&1

    # dmesg
    dmesg -T > "${OUTPUT_BASE}/dmesg_after.log" 2>/dev/null || dmesg > "${OUTPUT_BASE}/dmesg_after.log" 2>/dev/null || true

    # NVMe SMART
    if command -v nvme &>/dev/null; then
        for dev in $(get_nvme_devices); do
            {
                echo "=== /dev/${dev} smart-log ==="
                nvme smart-log "/dev/${dev}" 2>/dev/null || echo "unavailable"
            } > "${OUTPUT_BASE}/nvme_${dev}_smart_after.log" 2>&1
        done
    fi

    # dmesg 异常检查
    {
        echo "=== dmesg anomaly scan ==="
        if [ -f "${OUTPUT_BASE}/dmesg_after.log" ]; then
            local hits=$(grep -c -i -E "error|fail|bug|oops|panic|call trace" "${OUTPUT_BASE}/dmesg_after.log" 2>/dev/null || true)
            echo "Keyword hit count: ${hits:-0}"
            if [ "${hits:-0}" -gt 0 ]; then
                echo ""
                echo "--- Matching lines (review required) ---"
                grep -i -E "error|fail|bug|oops|panic|call trace" "${OUTPUT_BASE}/dmesg_after.log" 2>/dev/null || true
            fi
        fi
    } > "${OUTPUT_BASE}/dmesg_analysis.log" 2>&1

    # 汇总日志
    {
        echo "===== Stress Test Summary ====="
        echo "Start: $(cat "${OUTPUT_BASE}/test_start_time.log" 2>/dev/null || echo N/A)"
        echo "End:   $(cat "${OUTPUT_BASE}/test_end_time.log" 2>/dev/null || echo N/A)"
        echo ""
        echo "=== Log files ==="
        find "${OUTPUT_BASE}" -type f | sort
    } > "${OUTPUT_BASE}/result_summary.log" 2>&1

    _log "Post-test info collected."
}

# ---- 状态查询 ----
do_status() {
    if [ ! -f "${STATE_FILE}" ]; then
        _log "Test not running (no state file found)"
        return 1
    fi

    local state=$(cat "${STATE_FILE}" 2>/dev/null || echo "UNKNOWN")
    _log "Test status: ${state}"

    if [ -f "${STATE_FILE}.dir" ]; then
        source "${STATE_FILE}.dir"
        _log "Log dir: ${LOG_DIR:-N/A}"
    fi

    if [ -f "${PID_FILE}" ]; then
        _log "Active PIDs:"
        while read -r line; do
            local pname="${line%%:*}"
            local ppid="${line##*:}"
            if kill -0 "${ppid}" 2>/dev/null; then
                _log "  [RUNNING] ${pname} (PID: ${ppid})"
            else
                _log "  [DEAD]    ${pname} (PID: ${ppid})"
            fi
        done < "${PID_FILE}"
    fi

    echo ""
    echo "--- CPU ---"
    top -bn1 2>/dev/null | head -5 || true
    echo ""
    echo "--- Memory ---"
    free -h
    echo ""
    echo "--- Disk IO ---"
    iostat -x 1 1 2>/dev/null || echo "iostat unavailable"
}

# ---- Dryrun (30秒验证) ----
do_dryrun() {
    check_root
    check_dependencies
    init_log_dir

    _log "=========================================="
    _log "Dryrun Test (30 seconds)"
    _log "=========================================="
    echo "$(date '+%Y-%m-%d %H:%M:%S')" > "${OUTPUT_BASE}/dryrun_start_time.log"

    collect_pre_info

    # stress 30秒
    _log "Starting stress (30s)..."
    local cpu_cores=$(nproc)
    if [ "${STRESS_CMD}" = "stress-ng" ]; then
        stress-ng -c "${cpu_cores}" -m 1 --vm-bytes "50%" --vm-keep \
            --timeout 30 --metrics-brief \
            --log-file "${OUTPUT_BASE}/stress_dryrun.log" &
        local spid=$!
    else
        local mem_total_kb=$(grep MemTotal /proc/meminfo | awk '{print $2}')
        local stress_mem_mb=$(( mem_total_kb * 50 / 100 / 1024 ))
        stress --cpu "${cpu_cores}" --vm 1 --vm-bytes "${stress_mem_mb}M" --vm-keep \
            --timeout 30 -v \
            > "${OUTPUT_BASE}/stress_dryrun.log" 2>&1 &
        local spid=$!
    fi

    # fio 30秒 (所有 NVMe)
    local nvme_devices=($(get_nvme_devices))
    if [ ${#nvme_devices[@]} -gt 0 ]; then
        _log "Starting fio on ${#nvme_devices[@]} NVMe device(s) (30s)..."
        for dev in "${nvme_devices[@]}"; do
            _log "  /dev/${dev}..."
            fio \
                --name="dryrun_${dev}" \
                --filename="/dev/${dev}" \
                --rw=randrw --rwmixread=70 \
                --bs=4k --numjobs=1 --iodepth=4 \
                --ioengine=libaio --direct=1 \
                --time_based --runtime=30 --size=1G \
                --group_reporting \
                --output="${OUTPUT_BASE}/fio_${dev}_dryrun.log" &
        done
    else
        _log "No NVMe devices found, skipping disk stress"
    fi

    _log "Waiting 30 seconds..."
    sleep 32

    # 等待所有后台进程结束
    wait 2>/dev/null || true

    echo "$(date '+%Y-%m-%d %H:%M:%S')" > "${OUTPUT_BASE}/dryrun_end_time.log"

    collect_post_info

    _log "=========================================="
    _log "Dryrun completed"
    _log "Log dir: ${OUTPUT_BASE}"
    _log "=========================================="

    # 打印结果摘要
    {
        echo ""
        echo "=== Dryrun Summary ==="
        echo "Start: $(cat "${OUTPUT_BASE}/dryrun_start_time.log")"
        echo "End:   $(cat "${OUTPUT_BASE}/dryrun_end_time.log")"
        echo ""
        if [ -f "${OUTPUT_BASE}/stress_dryrun.log" ]; then
            echo "--- stress result ---"
            cat "${OUTPUT_BASE}/stress_dryrun.log"
        fi
        for dev in "${nvme_devices[@]}"; do
            if [ -f "${OUTPUT_BASE}/fio_${dev}_dryrun.log" ]; then
                echo ""
                echo "--- fio /dev/${dev} ---"
                grep -E "^\s*(read|write):" "${OUTPUT_BASE}/fio_${dev}_dryrun.log" 2>/dev/null || echo "no data"
            fi
        done
    } | tee -a "${OUTPUT_BASE}/dryrun_summary.log"
}

# ---- Usage ----
usage() {
    echo "Usage: $0 {start|stop|status|dryrun}"
    echo ""
    echo "Commands:"
    echo "  start     Start CPU/memory/NVMe full stress test (continuous)"
    echo "  stop      Stop the stress test and collect results"
    echo "  status    Check running test status and resource usage"
    echo "  dryrun    Run 30-second verification test"
    echo ""
    echo "Examples:"
    echo "  $0 dryrun   # Verify first"
    echo "  $0 start    # Start stress test"
    echo "  $0 status   # Check progress"
    echo "  $0 stop     # Stop and collect"
}

# ---- Main ----
main() {
    case "${1:-}" in
        start)   do_start ;;
        stop)    do_stop ;;
        status)  do_status ;;
        dryrun)  do_dryrun ;;
        *)       usage; exit 1 ;;
    esac
}

main "$@"
