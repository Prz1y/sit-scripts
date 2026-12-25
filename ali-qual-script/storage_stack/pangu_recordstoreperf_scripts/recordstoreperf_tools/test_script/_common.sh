#!/bin/bash
# =============================================================================
# 公共函数及变量初始化（被各 case 脚本 source 引用）
# =============================================================================

# run_case 用到进程替换 >(...) 拆分 stdout/stderr，属 bash 特性；
# 若 case 被 sh / bash --posix 调起(会禁用进程替换)，自动改用 bash 重跑该 case。
if [ -z "${BASH_VERSION:-}" ] || shopt -qo posix 2>/dev/null; then
    exec bash "$0" "$@"
fi

set -e
set -o pipefail   # 关键: 让管道任一段失败都视为整个管道失败，避免 tee 屏蔽 recordstoreperf 的非 0 返回码

DEVICE=$1
if [ -z "$DEVICE" ]; then
    echo "错误: 请提供设备号，例如: sudo ./<case_name>.sh 0000:87:00.00"
    exit 1
fi

# 定位脚本所在目录及上级（recordstoreperf 二进制所在目录）
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# -----------------------------------------------------------------------------
# 通用函数库 & 配置（存在才 source；缺失时靠下方默认值兜底，保证可独立运行）
# 顺序: perf_lib.sh(round_mul) → disk.conf(CAPACITY_GB 等厂家资源) → test.conf(水位换算依赖 CAPACITY_GB)
# -----------------------------------------------------------------------------
[ -f "${ROOT_DIR}/lib/perf_lib.sh" ] && source "${ROOT_DIR}/lib/perf_lib.sh"
[ -f "${ROOT_DIR}/config/disk.conf" ] && source "${ROOT_DIR}/config/disk.conf"
# CAPACITY_GB 非正整数(如 auto/空)时回退默认，须在 test.conf 之前(水位换算依赖它)
case "${CAPACITY_GB:-}" in ''|*[!0-9]*) CAPACITY_GB=7680 ;; esac
[ -f "${ROOT_DIR}/config/test.conf" ] && source "${ROOT_DIR}/config/test.conf"

# 配置项兜底默认值（未提供 config 时 case 仍可跑，且水位≈历史写死值）
: "${CAPACITY_GB:=7680}"
: "${GC_FILL_RATIO:=0.78}"
: "${GC_FILL_GB:=6000}"
: "${STAB_RATIO_LIST:=0.573 0.625 0.677 0.729 0.781 0.833 0.885}"
: "${DR_R0_GB:=1000}"
: "${DR_R1_GB:=5000}"
: "${CONTINUE_ON_FAIL:=0}"
: "${DRY_RUN:=0}"
: "${PERF_PID_REGISTRY:=$(perf_pid_registry_file "${ROOT_DIR}" 2>/dev/null || printf '%s/results/.running_pids.tsv' "${ROOT_DIR}")}"
# 结果目录：
#   - 若 driver 通过 PERF_RESULT_DIR 指定（每 case 一个归档目录），则用它；
#   - 否则(单独运行 case)沿用 时间戳目录，保持向后兼容。
if [ -n "${PERF_RESULT_DIR:-}" ]; then
    RESULT_DIR="${PERF_RESULT_DIR}"
else
    TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    RESULT_DIR="${ROOT_DIR}/results/${DEVICE}/${TIMESTAMP}"
fi
mkdir -p "${RESULT_DIR}"
LOG_PREFIX="${RESULT_DIR}"

# -----------------------------------------------------------------------------
# recordstoreperf 工作目录隔离
#   recordstoreperf 会在启动目录写固定名称日志。多盘并发时，每盘每次 run 使用
#   独立启动目录和独立二进制副本，避免 recordstoreperf.LOG* 互相覆盖。
#   结果归档仍保持在 RESULT_DIR 下；driver 可通过 PERF_WORK_DIR 指定 run 级工作目录。
# -----------------------------------------------------------------------------
PERF_ROOT_BIN="${ROOT_DIR}/recordstoreperf"
PERF_ROOT_LOG_CONF="${ROOT_DIR}/config/log.conf"
: "${PERF_WORK_DIR:=${RESULT_DIR}/workdir}"
PERF_WORK_BIN="${PERF_WORK_DIR}/recordstoreperf"
PERF_WORK_LOG_CONF="${PERF_WORK_DIR}/apsara_log_conf.json"
mkdir -p "${PERF_WORK_DIR}"

if [ "${DRY_RUN}" != "1" ]; then
    if [ ! -x "${PERF_ROOT_BIN}" ]; then
        echo "错误: 未找到可执行的 recordstoreperf: ${PERF_ROOT_BIN}"
        echo "请将二进制放到仓库根目录并 chmod +x"
        exit 1
    fi
    if [ ! -f "${PERF_ROOT_LOG_CONF}" ]; then
        echo "错误: 未找到日志配置文件: ${PERF_ROOT_LOG_CONF}"
        echo "请将 config/log.conf 放到仓库配置目录；运行时会复制为 workdir/apsara_log_conf.json"
        exit 1
    fi
    cp -f -p "${PERF_ROOT_BIN}" "${PERF_WORK_BIN}"
    chmod +x "${PERF_WORK_BIN}" 2>/dev/null || true
    cp -f -p "${PERF_ROOT_LOG_CONF}" "${PERF_WORK_LOG_CONF}"
fi

PERF_BIN="${PERF_WORK_BIN}"

hex_digit_value_common() {
    case "$1" in
        0) echo 0 ;; 1) echo 1 ;; 2) echo 2 ;; 3) echo 3 ;;
        4) echo 4 ;; 5) echo 5 ;; 6) echo 6 ;; 7) echo 7 ;;
        8) echo 8 ;; 9) echo 9 ;; a|A) echo 10 ;; b|B) echo 11 ;;
        c|C) echo 12 ;; d|D) echo 13 ;; e|E) echo 14 ;; f|F) echo 15 ;;
        *) return 1 ;;
    esac
}

cpu_bit_hex_digit_common() {
    case "$1" in
        0) echo 1 ;; 1) echo 2 ;; 2) echo 4 ;; 3) echo 8 ;;
        *) return 1 ;;
    esac
}

cpu_mask_to_cpu_id_common() {   # <hex-mask>; 要求单 CPU mask
    local mask="$1" val len i ch nibble bit cpu=0 found=""
    mask="${mask#0x}"; mask="${mask#0X}"; mask="${mask//,/}"
    [ -n "${mask}" ] || return 1
    len=${#mask}
    for ((i=len-1; i>=0; i--)); do
        ch="${mask:i:1}"
        nibble=$(hex_digit_value_common "${ch}") || return 1
        for bit in 0 1 2 3; do
            if [ $((nibble & (1 << bit))) -ne 0 ]; then
                [ -z "${found}" ] || return 2
                found="${cpu}"
            fi
            cpu=$((cpu + 1))
        done
    done
    [ -n "${found}" ] || return 1
    printf '%s\n' "${found}"
}

cpu_id_to_mask_common() {   # <cpu-id>; 生成单 bit hex bitmap
    local cpu="$1" nibble bit digit zeros="" i body
    case "${cpu}" in ''|*[!0-9]*) return 1 ;; esac
    nibble=$((cpu / 4))
    bit=$((cpu % 4))
    digit=$(cpu_bit_hex_digit_common "${bit}") || return 1
    for ((i=0; i<nibble; i++)); do
        zeros="${zeros}0"
    done
    body="${digit}${zeros}"
    [ "${#body}" -eq 1 ] && body="0${body}"
    printf '0x%s\n' "${body}"
}

perf_cpu_bind_arg_common() {   # <cpu-mask-or-cpu-id>
    local spec="$1"
    case "${spec}" in
        0x*|0X*) cpu_mask_to_cpu_id_common "${spec}" ;;
        ''|*[!0-9]*) return 1 ;;
        *) printf '%s\n' "${spec}" ;;
    esac
}

normalize_sysfs_bdf_common() {
    printf '%s\n' "$1" | sed 's/\.\([0-9]\)[0-9]$/.\1/'
}

cpu_numa_node_common() {   # <cpu-id>
    local cpu="$1" p
    for p in /sys/devices/system/cpu/cpu"${cpu}"/node[0-9]*; do
        [ -e "${p}" ] || continue
        basename "${p}" | sed 's/^node//'
        return 0
    done
    return 1
}

disk_numa_node_common() {   # <recordstoreperf-bdf-or-sysfs-bdf>
    local bdf="$1" sysfs_bdf node_file node
    sysfs_bdf=$(normalize_sysfs_bdf_common "${bdf}")
    node_file="/sys/bus/pci/devices/${sysfs_bdf}/numa_node"
    [ -r "${node_file}" ] || return 1
    node=$(cat "${node_file}" 2>/dev/null)
    case "${node}" in
        ''|*[!0-9]*|-*) return 1 ;;
        *) printf '%s\n' "${node}" ;;
    esac
}

offset_perf_cpu_id_common() {   # <base-cpu-id> [device]
    local base_cpu="$1" device="${2:-}" base_node="" disk_node="" cand cand_node
    case "${base_cpu}" in ''|*[!0-9]*) return 1 ;; esac

    base_node=$(cpu_numa_node_common "${base_cpu}" 2>/dev/null || true)
    [ -n "${device}" ] && disk_node=$(disk_numa_node_common "${device}" 2>/dev/null || true)

    # 无 sysfs/NUMA 信息时保留可独立 dry-run 的能力；正式 Linux 环境会走下面的同 node 校验。
    if [ -z "${base_node}" ] && [ -z "${disk_node}" ]; then
        printf '%s\n' "$((base_cpu + 2))"
        return 0
    fi

    for cand in "$((base_cpu + 2))" "$((base_cpu - 2))"; do
        [ "${cand}" -ge 0 ] 2>/dev/null || continue
        cand_node=$(cpu_numa_node_common "${cand}" 2>/dev/null || true)
        [ -n "${cand_node}" ] || continue
        [ -n "${base_node}" ] && [ "${cand_node}" != "${base_node}" ] && continue
        [ -n "${disk_node}" ] && [ "${cand_node}" != "${disk_node}" ] && continue
        printf '%s\n' "${cand}"
        return 0
    done

    return 2
}

manual_io_thread_cpu_spec_common() {   # <device>
    local device="$1" dev_norm cfg_norm i d cpu
    dev_norm=$(normalize_sysfs_bdf_common "${device}")

    if [ -n "${PERF_IO_THREAD_CPU:-}" ]; then
        printf '%s\n' "${PERF_IO_THREAD_CPU}"
        return 0
    fi

    if [ -n "${SERIAL_IO_THREAD_CPU:-}" ] && [ -n "${SERIAL_DISK:-}" ]; then
        cfg_norm=$(normalize_sysfs_bdf_common "${SERIAL_DISK}")
        if [ "${dev_norm}" = "${cfg_norm}" ]; then
            printf '%s\n' "${SERIAL_IO_THREAD_CPU}"
            return 0
        fi
    fi

    i=0
    for d in ${PARALLEL_DISKS:-}; do
        i=$((i + 1))
        cfg_norm=$(normalize_sysfs_bdf_common "${d}")
        [ "${dev_norm}" = "${cfg_norm}" ] || continue
        cpu=$(printf '%s\n' "${PARALLEL_IO_THREAD_CPUS:-}" | awk -v idx="${i}" '{print $idx}')
        [ -n "${cpu}" ] || return 1
        printf '%s\n' "${cpu}"
        return 0
    done

    return 1
}

validate_io_thread_cpu_same_node_common() {   # <base-cpu> <io-cpu> [device]
    local base_cpu="$1" io_cpu="$2" device="${3:-}" base_node="" io_node="" disk_node=""
    base_node=$(cpu_numa_node_common "${base_cpu}" 2>/dev/null || true)
    io_node=$(cpu_numa_node_common "${io_cpu}" 2>/dev/null || true)
    [ -n "${device}" ] && disk_node=$(disk_numa_node_common "${device}" 2>/dev/null || true)

    # 非 Linux / 无 sysfs 环境保留 dry-run 能力。
    [ -z "${base_node}" ] && [ -z "${io_node}" ] && [ -z "${disk_node}" ] && return 0

    [ -n "${io_node}" ] || return 1
    [ -n "${base_node}" ] && [ "${io_node}" != "${base_node}" ] && return 2
    [ -n "${disk_node}" ] && [ "${io_node}" != "${disk_node}" ] && return 3
    return 0
}

# 多盘并行时，通过环境变量 PERF_CPU_MASK 指定 CPU 绑核。
# 兼容 CPU id 或单 bit mask。
#   - --core_mask 使用配置/推荐 CPU 对应的单 bit mask
#   - --perf_cs_IOThreadBindCpuId 优先使用手动 PERF_IO_THREAD_CPU/SERIAL_IO_THREAD_CPU/PARALLEL_IO_THREAD_CPUS，
#     未配置时自动使用同 NUMA node 内错开 2 的 CPU，避免和 core_mask 同核
if [ -n "${PERF_CPU_MASK:-}" ]; then
    PERF_BASE_CPU_ID="$(perf_cpu_bind_arg_common "${PERF_CPU_MASK}")" || {
        echo "错误: PERF_CPU_MASK=${PERF_CPU_MASK} 无法转换为单个 CPU id"
        exit 1
    }
    PERF_CORE_MASK="$(cpu_id_to_mask_common "${PERF_BASE_CPU_ID}")" || {
        echo "错误: CPU id ${PERF_BASE_CPU_ID} 无法转换为 core mask"
        exit 1
    }
    PERF_IO_THREAD_SPEC="$(manual_io_thread_cpu_spec_common "${DEVICE}" || true)"
    if [ -n "${PERF_IO_THREAD_SPEC}" ]; then
        PERF_CPU_ID="$(perf_cpu_bind_arg_common "${PERF_IO_THREAD_SPEC}")" || {
            echo "错误: PERF_IO_THREAD_CPU=${PERF_IO_THREAD_SPEC} 无法转换为单个 CPU id"
            exit 1
        }
        validate_io_thread_cpu_same_node_common "${PERF_BASE_CPU_ID}" "${PERF_CPU_ID}" "${DEVICE}" || {
            echo "错误: PERF_IO_THREAD_CPU=${PERF_IO_THREAD_SPEC}(CPU ${PERF_CPU_ID}) 与配置 CPU ${PERF_BASE_CPU_ID} 不在同一 NUMA node"
            echo "请将手动 IOThread CPU 配置为硬盘所在 node 内的物理核"
            exit 1
        }
    else
        PERF_CPU_ID="$(offset_perf_cpu_id_common "${PERF_BASE_CPU_ID}" "${DEVICE}")" || {
            echo "错误: PERF_CPU_MASK=${PERF_CPU_MASK}(CPU ${PERF_BASE_CPU_ID}) 无法找到同 NUMA node 内错开 2 的 CPU"
            echo "请调整 disk.conf 中该盘 CPU，避免 +2/-2 后跨到其他 NUMA node；或配置 PERF_IO_THREAD_CPU/SERIAL_IO_THREAD_CPU/PARALLEL_IO_THREAD_CPUS 手动指定"
            exit 1
        }
    fi
    PERF_BIN="${PERF_BIN} --perf_cs_IOThreadBindCpuId=${PERF_CPU_ID} --core_mask=${PERF_CORE_MASK}"
fi

# 从独立工作目录启动 recordstoreperf，使其自带 recordstoreperf.LOG* 落到 run 级工作目录内。
cd "${PERF_WORK_DIR}"

# 结果统计（供部分失败汇总 / driver 抓取）
COMBO_TOTAL=0
COMBO_FAIL_COUNT=0
COMBO_RESULTS_TSV="${RESULT_DIR}/combo_results.tsv"
FAILED_COMBOS_FILE="${RESULT_DIR}/failed_combos.txt"

echo "=========================================================="
echo " 设备: ${DEVICE}"
echo " 结果目录: ${RESULT_DIR}"
echo " 工作目录: ${PERF_WORK_DIR}"
echo " 开始时间: $(date)"
if [ "${DRY_RUN}" = "1" ]; then
    echo " *** DRY-RUN 预演模式: 只打印命令，不执行 ***"
fi
echo "=========================================================="

# -----------------------------------------------------------------------------
# fill <ratio> : 按被测盘容量返回整百 GB，供 case 用 --datasize=$(fill 0.78)g
# 换算后按最近整百取整（不出现零头/小数）；无 perf_lib 时退化为 awk 直算
# -----------------------------------------------------------------------------
fill() {
    local ratio="${1:-$GC_FILL_RATIO}"
    if declare -f round_mul_100 >/dev/null 2>&1; then
        round_mul_100 "${CAPACITY_GB}" "${ratio}"
    else
        awk -v a="${CAPACITY_GB}" -v b="${ratio}" 'BEGIN { printf "%d", int((a * b) / 100 + 0.5) * 100 }'
    fi
}

# fill_ratio_list "<ratio list>" : 将水位比例列表换算为去重后的整百 GB datasize 列表
fill_ratio_list() {
    local ratio ds
    local result=()
    for ratio in $*; do
        ds="$(fill "${ratio}")"
        case " ${result[*]} " in
            *" ${ds} "*) ;;
            *) result+=("${ds}") ;;
        esac
    done
    printf '%s\n' "${result[@]}"
}

# -----------------------------------------------------------------------------
# 封装运行函数：拆分归档日志 + 打印进度 + 显式校验退出码
#   - 每个组合输出拆成两个文件(均在 cases/<case>/ 下):
#       <combo>.log     : 执行日志 (recordstoreperf 的 stderr —— 运行/进度/报错)
#       <combo>.result  : 结果输出 (recordstoreperf 的 stdout —— 结果指标)
#     两股输出同时实时透传到终端/driver.log；用 $? 直接取 perf 退出码(命令非管道)
#   - DRY_RUN=1        : 只打印命令，不执行
#   - CONTINUE_ON_FAIL : 1=单组合失败不中断，跑完汇总；0=遇错即停(维持 set -e)
# -----------------------------------------------------------------------------
run_case() {
    local case_name=$1
    shift
    local log_file="${LOG_PREFIX}/${case_name}.log"
    local result_file="${LOG_PREFIX}/${case_name}.result"
    local cmd_file="${LOG_PREFIX}/${case_name}.cmd"
    COMBO_TOTAL=$((COMBO_TOTAL + 1))

    echo ""
    echo "----------------------------------------------------------"
    echo " [开始] ${case_name}"
    echo " 时间: $(date)"
    echo " 命令: $*"
    echo "----------------------------------------------------------"

    # 预演模式：不执行；把计划命令写到 per-case 目录的 <combo>.cmd，便于逐条 review
    if [ "${DRY_RUN}" = "1" ]; then
        printf '%s\n' "$*" > "${cmd_file}"
        echo " [DRY-RUN] 跳过实际执行 -> 计划命令: ${cmd_file}"
        printf '%s\t%s\t%s\n' "${case_name}" "DRY" "0" >> "${COMBO_RESULTS_TSV}"
        return 0
    fi

    local start_ts cmd_pid
    start_ts=$(date +%s)
    # 临时关闭 set -e；stdout→.result, stderr→.log，各自 tee 后仍透传到终端。
    # 用进程替换而非管道，故 $? 就是 recordstoreperf 的真实退出码(无需 PIPESTATUS)。
    set +e
    "$@" > >(tee "${result_file}") 2> >(tee "${log_file}" >&2) &
    cmd_pid=$!
    if declare -f perf_pid_registry_start >/dev/null 2>&1; then
        perf_pid_registry_start "${PERF_PID_REGISTRY}" "${cmd_pid}" "$$" "recordstoreperf" "${DEVICE}" "${RESULT_DIR}" "${case_name}" "$*"
    fi
    wait "${cmd_pid}"
    local rc=$?
    if declare -f perf_pid_registry_end >/dev/null 2>&1; then
        perf_pid_registry_end "${PERF_PID_REGISTRY}" "${cmd_pid}" "$$" "recordstoreperf" "${DEVICE}" "${RESULT_DIR}" "${case_name}" "$*"
    fi
    set -e
    local elapsed=$(( $(date +%s) - start_ts ))

    printf '%s\t%s\t%s\n' "${case_name}" "${rc}" "${elapsed}" >> "${COMBO_RESULTS_TSV}"

    if [ "${rc}" -ne 0 ]; then
        # 保留 " [失败] " 前缀格式：run_tests.sh 依赖它抓取失败组合明细
        echo " [失败] ${case_name} (rc=${rc}, 耗时 ${elapsed}s) -> 日志 ${log_file} / 结果 ${result_file}"
        echo "${case_name} rc=${rc}" >> "${FAILED_COMBOS_FILE}"
        COMBO_FAIL_COUNT=$((COMBO_FAIL_COUNT + 1))
        if [ "${CONTINUE_ON_FAIL}" = "1" ]; then
            return 0   # 吞掉返回码，让 set -e 不中断，继续跑后续组合
        fi
        return ${rc}
    fi
    echo " [完成] ${case_name} (耗时 ${elapsed}s) -> 日志 ${log_file} / 结果 ${result_file}"
    return 0
}

# -----------------------------------------------------------------------------
# 退出钩子：只要本 case 内出现过失败组合，结尾打印小结并以非 0 退出
#   - 保证即便 CONTINUE_ON_FAIL=1 吞了返回码，case 整体仍被 driver 判为 FAIL
# -----------------------------------------------------------------------------
_common_on_exit() {
    local ec=$?
    if [ "${COMBO_FAIL_COUNT:-0}" -gt 0 ]; then
        echo ""
        echo "=========================================================="
        echo " 本 case 组合汇总: 共 ${COMBO_TOTAL} 组, 失败 ${COMBO_FAIL_COUNT} 组"
        echo " 失败组合清单: ${FAILED_COMBOS_FILE}"
        echo "=========================================================="
        exit 1
    fi
    exit "${ec}"
}
trap _common_on_exit EXIT
