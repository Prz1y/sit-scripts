#!/usr/bin/env bash
# =============================================================================
# case22_data_retention.sh —— Case 22 Data Retention 独立操作脚本
#
# 用法:
#   # Day0 前环境检查
#   sudo ./tools/case22_data_retention.sh --precheck <deviceId>
#
#   # 上电后只恢复用户态驱动绑定，不格式化、不写盘
#   sudo ./tools/case22_data_retention.sh --bind-uio <deviceId>
#
#   # Day0: 写入数据 + Day0 nogc/withgc 读基线，走 run_tests.sh 标准归档
#   sudo ./tools/case22_data_retention.sh --day0 <deviceId>
#
#   # Day7-Day14: 只读复测，不执行 fio_clean，不格式化
#   sudo ./tools/case22_data_retention.sh --day day7 <deviceId>
#   sudo ./tools/case22_data_retention.sh --day day8 <deviceId>
#
#   # 打包结果；不指定 deviceId 时打包整个 results/
#   ./tools/case22_data_retention.sh --pack [deviceId]
#
# 可选:
#   --r0-gb <GB>       覆盖 region0 数据量，必须与 Day0 一致
#   --r1-gb <GB>       覆盖 region1 数据量，必须与 Day0 一致
#   --runtime <sec>    Day7-Day14 读测试 runtime，默认 300
#   --warmup-nogc <s>  nogc warmup，默认 300
#   --warmup-withgc <s> withgc warmup，默认 120
#   --out-dir <dir>    指定 Day7-Day14 输出目录
#   --operator <name>   记录执行人/厂商操作人到审计文件
#   --ticket <id>       记录工单/测试单号到审计文件
#   --note <text>       记录本次上下电/操作说明到审计文件
#   --dry-run          只打印命令，不执行
# =============================================================================

if [ -z "${BASH_VERSION:-}" ] || shopt -qo posix 2>/dev/null; then
    exec bash "$0" "$@"
fi

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ORIG_ARGS=("$@")

MODE=""
DAY=""
DEVICE=""
R0_GB=""
R1_GB=""
RUNTIME=300
WARMUP_NOGC=300
WARMUP_WITHGC=120
OUT_DIR=""
DRY_RUN=0
OPERATOR=""
TICKET=""
NOTE=""

usage() {
    awk 'NR >= 2 { if ($0 !~ /^#/) exit; sub(/^# ?/, ""); print }' "$0"
}

need_val() {
    [ $# -ge 2 ] || { echo "[FAIL] 选项 $1 需要参数" >&2; exit 2; }
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --day0)
            MODE=day0
            shift
            ;;
        --precheck)
            MODE=precheck
            shift
            ;;
        --bind-uio)
            MODE=bind_uio
            shift
            ;;
        --pack)
            MODE=pack
            shift
            ;;
        --day)
            need_val "$@"
            MODE=readonly
            DAY="$2"
            shift 2
            ;;
        --day=*)
            MODE=readonly
            DAY="${1#*=}"
            shift
            ;;
        --r0-gb)
            need_val "$@"
            R0_GB="$2"
            shift 2
            ;;
        --r0-gb=*)
            R0_GB="${1#*=}"
            shift
            ;;
        --r1-gb)
            need_val "$@"
            R1_GB="$2"
            shift 2
            ;;
        --r1-gb=*)
            R1_GB="${1#*=}"
            shift
            ;;
        --runtime)
            need_val "$@"
            RUNTIME="$2"
            shift 2
            ;;
        --runtime=*)
            RUNTIME="${1#*=}"
            shift
            ;;
        --warmup-nogc)
            need_val "$@"
            WARMUP_NOGC="$2"
            shift 2
            ;;
        --warmup-nogc=*)
            WARMUP_NOGC="${1#*=}"
            shift
            ;;
        --warmup-withgc)
            need_val "$@"
            WARMUP_WITHGC="$2"
            shift 2
            ;;
        --warmup-withgc=*)
            WARMUP_WITHGC="${1#*=}"
            shift
            ;;
        --out-dir)
            need_val "$@"
            OUT_DIR="$2"
            shift 2
            ;;
        --out-dir=*)
            OUT_DIR="${1#*=}"
            shift
            ;;
        --operator)
            need_val "$@"
            OPERATOR="$2"
            shift 2
            ;;
        --operator=*)
            OPERATOR="${1#*=}"
            shift
            ;;
        --ticket)
            need_val "$@"
            TICKET="$2"
            shift 2
            ;;
        --ticket=*)
            TICKET="${1#*=}"
            shift
            ;;
        --note)
            need_val "$@"
            NOTE="$2"
            shift 2
            ;;
        --note=*)
            NOTE="${1#*=}"
            shift
            ;;
        --dry-run)
            DRY_RUN=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "[FAIL] 未知参数: $1" >&2
            usage >&2
            exit 2
            ;;
        *)
            if [ -z "$DEVICE" ]; then
                DEVICE="$1"
            else
                echo "[FAIL] 重复指定 deviceId: ${DEVICE} / $1" >&2
                exit 2
            fi
            shift
            ;;
    esac
done

[ -n "$MODE" ] || { echo "[FAIL] 必须指定 --day0 或 --day day7/day8/..." >&2; usage >&2; exit 2; }
if [ "$MODE" != "pack" ]; then
    [ -n "$DEVICE" ] || { echo "[FAIL] 必须指定 deviceId，例如 0000:81:00.00" >&2; usage >&2; exit 2; }
fi

case "$DAY" in
    ""|day[0-9]|day[0-9][0-9]) ;;
    *)
        echo "[FAIL] --day 建议使用 day7/day8/.../day14 格式，当前: ${DAY}" >&2
        exit 2
        ;;
esac

case "$RUNTIME$WARMUP_NOGC$WARMUP_WITHGC" in
    *[!0-9]*)
        echo "[FAIL] runtime/warmup 必须为整数秒" >&2
        exit 2
        ;;
esac

if [ "$DRY_RUN" != "1" ] && [ "$MODE" != "pack" ] && [ "$(id -u)" -ne 0 ]; then
    echo "[FAIL] 请使用 root 运行: sudo $0 ..." >&2
    exit 2
fi

if [ "$DRY_RUN" != "1" ] && [ "$MODE" != "precheck" ] && [ "$MODE" != "bind_uio" ] && [ "$MODE" != "pack" ] && [ ! -x "${ROOT_DIR}/recordstoreperf" ]; then
    echo "[FAIL] 未找到可执行 recordstoreperf: ${ROOT_DIR}/recordstoreperf" >&2
    exit 2
fi

if [ -f "${ROOT_DIR}/lib/perf_lib.sh" ]; then
    # shellcheck disable=SC1091
    source "${ROOT_DIR}/lib/perf_lib.sh"
fi
if [ -f "${ROOT_DIR}/config/disk.conf" ]; then
    # shellcheck disable=SC1091
    source "${ROOT_DIR}/config/disk.conf"
fi
case "${CAPACITY_GB:-}" in ''|*[!0-9]*) CAPACITY_GB=7680 ;; esac
if [ -f "${ROOT_DIR}/config/test.conf" ]; then
    # shellcheck disable=SC1091
    source "${ROOT_DIR}/config/test.conf"
fi

R0_GB="${R0_GB:-${DR_R0_GB:-1000}}"
R1_GB="${R1_GB:-${DR_R1_GB:-5000}}"

case "$R0_GB$R1_GB" in
    *[!0-9]*)
        echo "[FAIL] DR_R0_GB/DR_R1_GB 必须为整数 GB，当前 r0=${R0_GB}, r1=${R1_GB}" >&2
        exit 2
        ;;
esac

normalize_sysfs_bdf() {
    echo "$1" | sed 's/\.\([0-9]\)[0-9]$/.\1/'
}

case22_audit_dir() {
    if [ -n "${DEVICE}" ]; then
        printf '%s/results/%s/case22_audit\n' "${ROOT_DIR}" "${DEVICE}"
    else
        printf '%s/results/case22_audit\n' "${ROOT_DIR}"
    fi
}

read_one_line() {
    local file="$1"
    [ -r "${file}" ] || return 0
    head -1 "${file}" 2>/dev/null
}

collect_case22_audit() {   # <stage> <out_dir>
    local stage="$1" out_dir="$2" ts file sysfs_bdf driver node_path nvme_ctrl ns_node
    local boot_id uptime_raw btime uptime_since

    [ "$DRY_RUN" = "1" ] && return 0
    mkdir -p "${out_dir}" 2>/dev/null || return 0
    ts=$(date '+%Y%m%d_%H%M%S')
    file="${out_dir}/case22_${stage}_audit_${ts}.txt"

    sysfs_bdf=""
    if [ -n "${DEVICE}" ]; then
        sysfs_bdf=$(normalize_sysfs_bdf "${DEVICE}")
    fi

    driver="<unknown>"
    node_path=""
    ns_node=""
    if [ -n "${sysfs_bdf}" ] && [ -d "/sys/bus/pci/devices/${sysfs_bdf}" ]; then
        driver=$(basename "$(readlink "/sys/bus/pci/devices/${sysfs_bdf}/driver" 2>/dev/null)" 2>/dev/null || echo "<unbound>")
        node_path="/sys/bus/pci/devices/${sysfs_bdf}"
        if [ -d "${node_path}/nvme" ]; then
            nvme_ctrl=$(ls "${node_path}/nvme" 2>/dev/null | head -1)
            [ -n "${nvme_ctrl}" ] && ns_node="/dev/${nvme_ctrl}n1"
        fi
    fi

    boot_id=$(read_one_line /proc/sys/kernel/random/boot_id)
    uptime_raw=$(read_one_line /proc/uptime)
    btime=$(awk '/^btime /{print $2}' /proc/stat 2>/dev/null)
    uptime_since=$(uptime -s 2>/dev/null || true)

    {
        echo "Case 22 Data Retention audit"
        echo "stage=${stage}"
        echo "timestamp_local=$(date '+%Y-%m-%d %H:%M:%S %z')"
        echo "timestamp_utc=$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
        echo "epoch=$(date '+%s')"
        echo "operator=${OPERATOR:-}"
        echo "ticket=${TICKET:-}"
        echo "note=${NOTE:-}"
        echo "device=${DEVICE:-}"
        echo "sysfs_bdf=${sysfs_bdf}"
        echo "pci_driver=${driver}"
        echo "nvme_node=${ns_node:-}"
        echo "host=$(hostname 2>/dev/null || true)"
        echo "user=$(id 2>/dev/null || true)"
        echo "pwd=$(pwd)"
        echo "cmdline=$0 ${ORIG_ARGS[*]}"
        echo "kernel=$(uname -a 2>/dev/null || true)"
        echo "boot_id=${boot_id}"
        echo "uptime_raw=${uptime_raw}"
        echo "uptime_since=${uptime_since}"
        echo "boot_btime=${btime}"
        echo
        echo "---- pci ----"
        if [ -n "${sysfs_bdf}" ]; then
            lspci -s "${sysfs_bdf}" 2>/dev/null || true
            [ -r "/sys/bus/pci/devices/${sysfs_bdf}/numa_node" ] && echo "numa_node=$(cat "/sys/bus/pci/devices/${sysfs_bdf}/numa_node" 2>/dev/null)"
        fi
        echo
        echo "---- system boot evidence ----"
        who -b 2>/dev/null || true
        last -x reboot shutdown 2>/dev/null | head -20 || true
        echo
        echo "---- nvme list ----"
        if command -v nvme >/dev/null 2>&1; then
            nvme list 2>/dev/null || true
        else
            echo "nvme command not found"
        fi
        echo
        echo "---- nvme id-ctrl (${ns_node:-unavailable}) ----"
        if command -v nvme >/dev/null 2>&1 && [ -n "${ns_node}" ] && [ -b "${ns_node}" ]; then
            nvme id-ctrl "${ns_node}" 2>/dev/null || true
        else
            echo "skip: nvme node unavailable or not bound to kernel nvme driver"
        fi
        echo
        echo "---- nvme smart-log (${ns_node:-unavailable}) ----"
        if command -v nvme >/dev/null 2>&1 && [ -n "${ns_node}" ] && [ -b "${ns_node}" ]; then
            nvme smart-log "${ns_node}" 2>/dev/null || true
        else
            echo "skip: nvme node unavailable or not bound to kernel nvme driver"
        fi
    } > "${file}" 2>&1

    echo "[INFO] Case22 审计信息已记录: ${file}"
}

run_precheck() {
    echo "=========================================================="
    echo " Case 22 环境预检"
    echo " 设备: ${DEVICE}"
    echo "=========================================================="
    if [ "$DRY_RUN" = "1" ]; then
        echo "sudo ./env_check.sh ${DEVICE}"
        return 0
    fi
    collect_case22_audit "precheck_before" "$(case22_audit_dir)"
    (
        cd "${ROOT_DIR}" || exit 1
        ./env_check.sh "${DEVICE}"
    )
    collect_case22_audit "precheck_after" "$(case22_audit_dir)"
}

run_bind_uio() {
    local sysfs_bdf
    sysfs_bdf=$(normalize_sysfs_bdf "${DEVICE}")
    echo "=========================================================="
    echo " Case 22 绑定用户态驱动"
    echo " 设备: ${DEVICE}"
    echo " sysfs BDF: ${sysfs_bdf}"
    echo " 注意: 只切换驱动到 uio_pci_generic，不格式化、不执行 fio_clean"
    echo "=========================================================="
    if [ "$DRY_RUN" = "1" ]; then
        echo "sudo ./disk_bind_one_disk.sh uio_pci_generic ${sysfs_bdf}"
        return 0
    fi
    collect_case22_audit "bind_uio_before" "$(case22_audit_dir)"
    (
        cd "${ROOT_DIR}" || exit 1
        ./disk_bind_one_disk.sh uio_pci_generic "${sysfs_bdf}"
    )
    collect_case22_audit "bind_uio_after" "$(case22_audit_dir)"
}

run_pack_results() {
    echo "=========================================================="
    echo " Case 22 结果打包"
    echo " 范围: ${DEVICE:-全部 results/}"
    echo "=========================================================="
    if [ "$DRY_RUN" = "1" ]; then
        if [ -n "${DEVICE}" ]; then
            echo "./pack_results.sh ${DEVICE}"
        else
            echo "./pack_results.sh"
        fi
        return 0
    fi
    collect_case22_audit "pack_before" "$(case22_audit_dir)"
    (
        cd "${ROOT_DIR}" || exit 1
        if [ -n "${DEVICE}" ]; then
            ./pack_results.sh "${DEVICE}"
        else
            ./pack_results.sh
        fi
    )
    collect_case22_audit "pack_after" "$(case22_audit_dir)"
}

run_day0() {
    echo "=========================================================="
    echo " Case 22 Day0: fillup + Day0 nogc/withgc"
    echo " 设备: ${DEVICE}"
    echo " 数据量: DR_R0_GB=${R0_GB} DR_R1_GB=${R1_GB}"
    echo " 提醒: Day0 会执行 fio_clean 写盘"
    echo "=========================================================="

    if [ "$DRY_RUN" = "1" ]; then
        echo "DR_R0_GB=${R0_GB} DR_R1_GB=${R1_GB} sudo ./run_tests.sh ${DEVICE} 22_data_retention"
        return 0
    fi

    collect_case22_audit "day0_before" "$(case22_audit_dir)"
    (
        cd "${ROOT_DIR}" || exit 1
        DR_R0_GB="${R0_GB}" DR_R1_GB="${R1_GB}" sudo -E ./run_tests.sh "${DEVICE}" 22_data_retention
    )
    collect_case22_audit "day0_after" "$(case22_audit_dir)"
}

run_readonly_day() {
    local ts
    ts=$(date '+%Y%m%d_%H%M%S')
    OUT_DIR="${OUT_DIR:-${ROOT_DIR}/results/${DEVICE}/case22_${DAY}_${ts}}"
    WORK_DIR="${OUT_DIR}/workdir"

    mkdir -p "${WORK_DIR}" || exit 1

    {
        echo "Case 22 Data Retention readonly ${DAY}"
        echo "device=${DEVICE}"
        echo "date=$(date '+%Y-%m-%d %H:%M:%S')"
        echo "host=$(hostname 2>/dev/null || true)"
        echo "DR_R0_GB=${R0_GB}"
        echo "DR_R1_GB=${R1_GB}"
        echo "runtime=${RUNTIME}"
        echo "warmup_nogc=${WARMUP_NOGC}"
        echo "warmup_withgc=${WARMUP_WITHGC}"
        echo "note=readonly only; do not run fio_clean/format before Day14"
    } > "${OUT_DIR}/case22_${DAY}_meta.txt"
    collect_case22_audit "${DAY}_readonly_start" "${OUT_DIR}"

    echo "=========================================================="
    echo " Case 22 ${DAY}: readonly nogc + withgc"
    echo " 设备: ${DEVICE}"
    echo " 结果目录: ${OUT_DIR}"
    echo " 工作目录: ${WORK_DIR}"
    echo " 数据量: DR_R0_GB=${R0_GB} DR_R1_GB=${R1_GB}"
    echo " 注意: 本模式复用 test_script/22_data_retention.sh 的 readonly 阶段，只执行 fio，不执行 fio_clean/format"
    echo "=========================================================="

    (
        cd "${ROOT_DIR}" || exit 1
        CASE22_PHASE=readonly \
        CASE22_DAY="${DAY}" \
        CASE22_RUNTIME="${RUNTIME}" \
        CASE22_WARMUP_NOGC="${WARMUP_NOGC}" \
        CASE22_WARMUP_WITHGC="${WARMUP_WITHGC}" \
        DR_R0_GB="${R0_GB}" \
        DR_R1_GB="${R1_GB}" \
        PERF_RESULT_DIR="${OUT_DIR}" \
        PERF_WORK_DIR="${WORK_DIR}" \
        DRY_RUN="${DRY_RUN}" \
        ./test_script/22_data_retention.sh "${DEVICE}"
    )

    echo ""
    collect_case22_audit "${DAY}_readonly_end" "${OUT_DIR}"
    echo "[ OK ] Case 22 ${DAY} readonly 完成 -> ${OUT_DIR}"
}

case "$MODE" in
    precheck) run_precheck ;;
    bind_uio) run_bind_uio ;;
    pack)     run_pack_results ;;
    day0)     run_day0 ;;
    readonly) run_readonly_day ;;
    *)        echo "[FAIL] 内部错误: 未知模式 ${MODE}" >&2; exit 2 ;;
esac
