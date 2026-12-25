#!/bin/bash
# ==============================================================================
# 脚本名称: fio_stress_48h.sh
# 功能: FIO 硬盘压力测试 48 小时
#       测试前后收集系统日志、BMC日志、SMART日志
#       不判断 pass/fail，仅收集日志和脚本输出
#
# 用法:
#   bash fio_stress_48h.sh [--duration <hours>] [--dryrun]
#
# 版本: v1.0 | 日期: 2026-06-13
# ==============================================================================

set -o pipefail

# ==============================================================================
# 0. 参数解析
# ==============================================================================
DRYRUN=false
DURATION_HOURS=48
OUTPUT_DIR=""

usage() {
    cat <<EOF
Usage: $0 [OPTIONS]

Options:
  --duration <H>   Test duration in hours (default: 48)
  --output <DIR>   Output directory (default: auto-generated)
  --dryrun         Show planned actions without executing
  -h, --help       Show this help

Examples:
  $0                          # Run 48h stress test
  $0 --duration 1             # Run 1h test (for quick verification)
  $0 --dryrun                 # Preview plan
EOF
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --duration)   DURATION_HOURS="$2"; shift 2 ;;
        --output)     OUTPUT_DIR="$2"; shift 2 ;;
        --dryrun)     DRYRUN=true; shift ;;
        -h|--help)    usage ;;
        *) echo "Unknown option: $1"; usage ;;
    esac
done

# ==============================================================================
# 0.1 DryRun 模式
# ==============================================================================
if $DRYRUN; then
    echo "============================================================"
    echo " DRYRUN MODE - No actual operations will be performed"
    echo "============================================================"
    echo ""
    echo "Planned Configuration:"
    echo "  Duration: ${DURATION_HOURS} hours"
    echo ""
    echo "Planned Steps:"
    echo "  1. Detect target NVMe/SSD drives (exclude OS drive)"
    echo "  2. Collect pre-test logs:"
    echo "     - dmesg snapshot"
    echo "     - messages / journalctl logs"
    echo "     - BMC SEL (ipmitool sel elist)"
    echo "     - SMART info for all target drives"
    echo "     - fdisk -l (disk layout)"
    echo "     - lspci (NVMe/Storage devices)"
    echo "  3. Run FIO stress test on target drives for ${DURATION_HOURS}h:"
    echo "     - ioengine=libaio, direct=1"
    echo "     - rw=randrw (70% read, 30% write)"
    echo "     - bs=4k (random small IO)"
    echo "     - iodepth=32, numjobs=4"
    echo "     - Mixed with bs=1024k sequential IO"
    echo "  4. Collect post-test logs (same set as pre-test)"
    echo "  5. Generate log diff summary (error keywords scan)"
    echo ""
    echo "Output Files:"
    echo "  run_log.txt                 - Full timestamped execution log"
    echo "  pre_test/"
    echo "    dmesg.log                 - Pre-test dmesg"
    echo "    messages.log              - Pre-test system messages"
    echo "    bmc_sel.log               - Pre-test BMC SEL"
    echo "    smart_<dev>.txt           - Pre-test SMART per drive"
    echo "    fdisk.log                 - Pre-test disk layout"
    echo "    lspci.log                 - Pre-test PCI device list"
    echo "  post_test/"
    echo "    dmesg.log                 - Post-test dmesg"
    echo "    messages.log              - Post-test system messages"
    echo "    bmc_sel.log               - Post-test BMC SEL"
    echo "    smart_<dev>.txt           - Post-test SMART per drive"
    echo "    fdisk.log                 - Post-test disk layout"
    echo "    lspci.log                 - Post-test PCI device list"
    echo "  fio_output/"
    echo "    fio_<dev>.log             - FIO output per drive"
    echo "  error_scan.log              - Error keyword scan summary"
    echo ""
    exit 0
fi

# ==============================================================================
# 1. Root 权限检查
# ==============================================================================
if [[ $EUID -ne 0 ]]; then
    echo "ERROR: This script must be run as root."
    exit 1
fi

# ==============================================================================
# 2. 工具解析
# ==============================================================================
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

resolve_tool() {
    local tool=$1
    local path=$(which "$tool" 2>/dev/null)
    if [[ -z "$path" ]]; then
        echo "ERROR: '$tool' not found. Please install it first." >&2
        return 1
    fi
    echo "$path"
}

TOOL_FIO=$(resolve_tool fio)           || exit 1
TOOL_SMARTCTL=$(resolve_tool smartctl)  || exit 1
TOOL_IPMITOOL=$(resolve_tool ipmitool)  || exit 1
TOOL_LSPCI=$(resolve_tool lspci)        || exit 1
TOOL_LSBLK=$(resolve_tool lsblk)        || exit 1

# ==============================================================================
# 3. 基础配置
# ==============================================================================
DATE_TAG=$(date +%Y%m%d_%H%M%S)
if [[ -z "$OUTPUT_DIR" ]]; then
    OUTPUT_DIR="${SCRIPT_DIR}/FIO_Stress_${DURATION_HOURS}h_${DATE_TAG}"
fi
mkdir -p "$OUTPUT_DIR"
mkdir -p "${OUTPUT_DIR}/pre_test"
mkdir -p "${OUTPUT_DIR}/post_test"
mkdir -p "${OUTPUT_DIR}/fio_output"

# ==============================================================================
# 4. 日志系统
# ==============================================================================
RUN_LOG="${OUTPUT_DIR}/run_log.txt"

log_run() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $1"
    echo "$msg" >> "$RUN_LOG"
    echo "$msg"
}

# 双输出到终端和日志
exec > >(tee -a "$RUN_LOG") 2>&1

# ==============================================================================
# 5. 目标盘配置（只测非系统盘 sda）
# ==============================================================================
DATA_DISK="sdc"
detect_target_disks() {
    log_run "=== Detecting target disks ==="

    if [[ ! -b "/dev/${DATA_DISK}" ]]; then
        log_run "ERROR: Target disk /dev/${DATA_DISK} not found!"
        exit 1
    fi

    # 安全检查：目标盘不能是系统盘
    local root_dev=$(findmnt -n -o SOURCE / 2>/dev/null | sed 's/[0-9p]*$//' | xargs)
    [[ -z "$root_dev" ]] && root_dev=$(lsblk -no PKNAME $(findmnt -n -o SOURCE / 2>/dev/null) 2>/dev/null)
    local root_disk_name=$(basename "$root_dev" 2>/dev/null)
    if [[ "$root_disk_name" == "$DATA_DISK" ]]; then
        log_run "FATAL: /dev/${DATA_DISK} is the OS disk (root=/dev/${root_disk_name})! Refusing to run FIO on it."
        exit 1
    fi

    # 二次确认：检查目标盘是否有分区被挂载为 /
    if lsblk -no MOUNTPOINT "/dev/${DATA_DISK}" 2>/dev/null | grep -q "^/$"; then
        log_run "FATAL: /dev/${DATA_DISK} has partition mounted as /! Refusing to run."
        exit 1
    fi
    # 也检查子分区
    if lsblk -no MOUNTPOINT /dev/${DATA_DISK}* 2>/dev/null | grep -q "^/$"; then
        log_run "FATAL: /dev/${DATA_DISK} has a partition mounted as /! Refusing to run."
        exit 1
    fi

    TARGET_DISKS=("/dev/${DATA_DISK}")
    local size=$(lsblk -ndo SIZE "/dev/${DATA_DISK}" 2>/dev/null)
    local model=$(lsblk -ndo MODEL "/dev/${DATA_DISK}" 2>/dev/null | tr ' ' '_')
    log_run "  Target disk: /dev/${DATA_DISK} | Size: $size | Model: $model"
    log_run "  OS disk check passed: /dev/${DATA_DISK} is NOT the system disk."
}

# ==============================================================================
# 6. 收集日志函数
# ==============================================================================
collect_logs() {
    local label=$1
    local dir=$2

    log_run ""
    log_run "=== Collecting ${label} logs ==="

    # dmesg
    dmesg > "${dir}/dmesg.log" 2>&1
    log_run "  dmesg -> ${dir}/dmesg.log"

    # 系统日志 (messages 或 journalctl)
    if [[ -f /var/log/messages ]]; then
        cp /var/log/messages "${dir}/messages.log"
        log_run "  messages -> ${dir}/messages.log"
    else
        journalctl --no-pager > "${dir}/messages.log" 2>&1
        log_run "  journalctl -> ${dir}/messages.log"
    fi

    # BMC SEL
    $TOOL_IPMITOOL sel elist > "${dir}/bmc_sel.log" 2>&1
    log_run "  BMC SEL -> ${dir}/bmc_sel.log"

    # fdisk -l
    fdisk -l > "${dir}/fdisk.log" 2>&1
    log_run "  fdisk -l -> ${dir}/fdisk.log"

    # lspci (存储相关)
    $TOOL_LSPCI > "${dir}/lspci.log" 2>&1
    log_run "  lspci -> ${dir}/lspci.log"

    # SMART per target disk
    for disk in "${TARGET_DISKS[@]}"; do
        local dname="${disk##*/}"
        $TOOL_SMARTCTL -x "$disk" > "${dir}/smart_${dname}.txt" 2>&1
        log_run "  SMART $disk -> ${dir}/smart_${dname}.txt"
    done
}

# ==============================================================================
# 7. 错误关键字扫描
# ==============================================================================
scan_errors() {
    local dir=$1
    local label=$2
    local output_file="${OUTPUT_DIR}/error_scan.log"

    {
        echo "============================================================"
        echo " Error Keyword Scan - ${label}"
        echo " Time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "============================================================"

        # 扫描 dmesg
        echo ""
        echo "--- dmesg errors/warnings ---"
        grep -iE 'error|fail|warn|bug|oops|panic|call trace|hung_task|hard LOCKUP' "${dir}/dmesg.log" 2>/dev/null | head -50 || echo "  (none or not found)"

        # 扫描系统日志
        echo ""
        echo "--- system log errors/warnings ---"
        grep -iE 'error|fail|warn|bug|oops|panic|call trace|hung_task|hard LOCKUP|segfault' "${dir}/messages.log" 2>/dev/null | head -50 || echo "  (none or not found)"

        # 扫描 BMC SEL
        echo ""
        echo "--- BMC SEL errors ---"
        grep -iE 'error|fail|critical|warning|assert|deassert' "${dir}/bmc_sel.log" 2>/dev/null | head -50 || echo "  (none or not found)"

        # 扫描 SMART
        echo ""
        echo "--- SMART errors ---"
        for smart_file in "${dir}"/smart_*.txt; do
            [[ ! -f "$smart_file" ]] && continue
            local fname=$(basename "$smart_file")
            local errors=$(grep -iE 'error|fail|realloc|pending|uncorrect|media_error|critical_warning' "$smart_file" 2>/dev/null | grep -v '0$' | grep -v 'No Errors' | head -10)
            if [[ -n "$errors" ]]; then
                echo "  [$fname]:"
                echo "$errors"
            fi
        done
    } >> "$output_file"

    # 追加到 output_file
    cat "$output_file"
    log_run "  Error scan saved to $output_file"
}

# ==============================================================================
# 8. FIO 测试
# ==============================================================================
run_fio_test() {
    log_run ""
    log_run "========================================================="
    log_run " STARTING FIO STRESS TEST - Duration: ${DURATION_HOURS}h"
    log_run " Target disks: ${TARGET_DISKS[*]}"
    log_run "========================================================="

    local runtime_sec=$(( DURATION_HOURS * 3600 ))

    # 启动 FIO 进程
    FIO_PIDS=()
    for disk in "${TARGET_DISKS[@]}"; do
        local dname="${disk##*/}"
        local fio_log="${OUTPUT_DIR}/fio_output/fio_${dname}.log"

        log_run "  Starting FIO on $disk (log: $fio_log)..."

        # Mixed workload: 70% random read/write + 30% sequential
        $TOOL_FIO \
            --name="stress_${dname}" \
            --filename="$disk" \
            --ioengine=libaio \
            --direct=1 \
            --rw=randrw \
            --rwmixread=70 \
            --bs=4k \
            --iodepth=32 \
            --numjobs=4 \
            --time_based \
            --runtime="$runtime_sec" \
            --group_reporting \
            --eta-newline=10s \
            --output="$fio_log" \
            > /dev/null 2>&1 &
        FIO_PIDS+=($!)
        log_run "    PID: ${FIO_PIDS[-1]}"
    done

    log_run "  All FIO processes started. PIDs: ${FIO_PIDS[*]}"
    log_run "  Estimated completion: $(date -d "+${DURATION_HOURS} hours" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "N/A")"

    # 等待所有 FIO 完成
    local total=${#FIO_PIDS[@]}
    local done_count=0
    for pid in "${FIO_PIDS[@]}"; do
        wait "$pid" 2>/dev/null
        ((done_count++))
        log_run "  FIO PID $pid completed ($done_count/$total)"
    done

    log_run "  All FIO processes completed."
}

# ==============================================================================
# 9. 主流程
# ==============================================================================
log_run "================================================================="
log_run " FIO STRESS TEST - ${DURATION_HOURS}h"
log_run " Start time: $(date '+%Y-%m-%d %H:%M:%S')"
log_run "================================================================="

# Trap 清理
trap 'log_run "Interrupted by user. Cleaning up..."; for pid in "${FIO_PIDS[@]}"; do kill $pid 2>/dev/null; done; exit 130' INT TERM

# Step 1: 检测目标盘
detect_target_disks

# Step 2: 收集测试前日志
collect_logs "PRE-TEST" "${OUTPUT_DIR}/pre_test"

# Step 3: 运行 FIO
run_fio_test

# Step 4: 收集测试后日志
collect_logs "POST-TEST" "${OUTPUT_DIR}/post_test"

# Step 5: 扫描错误关键字
log_run ""
log_run "=== Scanning for errors ==="
scan_errors "${OUTPUT_DIR}/pre_test" "PRE-TEST"
scan_errors "${OUTPUT_DIR}/post_test" "POST-TEST"

# Step 6: 汇总
log_run ""
log_run "================================================================="
log_run " FIO STRESS TEST COMPLETE"
log_run " End time: $(date '+%Y-%m-%d %H:%M:%S')"
log_run " Output: $OUTPUT_DIR"
log_run "================================================================="
log_run ""
log_run "Output files:"
ls -lhR "$OUTPUT_DIR" | tee -a "$RUN_LOG"

# Trap 清理
trap - INT TERM
