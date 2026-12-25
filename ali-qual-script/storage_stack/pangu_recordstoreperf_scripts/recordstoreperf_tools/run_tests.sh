#!/bin/bash
# =============================================================================
# recordstoreperf 单盘性能测试一键脚本（注册式）
# -----------------------------------------------------------------------------
# 用法:
#   sudo ./run_tests.sh <deviceId> [case1 case2 ...]
#
# 示例:
#   # 运行下方 CASES 数组中所有未注释的 case（默认）
#   sudo ./run_tests.sh 0000:87:00.00
#
#   # 仅运行命令行指定的 case（覆盖默认列表）
#   sudo ./run_tests.sh 0000:87:00.00 01_seq_read 07_rand_write
#
#   # 列出所有可用 case 后退出
#   ./run_tests.sh --list
#
# 启用/禁用方式:
#   1) 在 CASES 数组中注释/取消注释对应行（推荐）
#   2) 命令行显式传入 case 名称（仅运行指定的）
# =============================================================================

# 本脚本依赖 bash 特性(数组/进程替换等)。若被 sh 或 bash --posix(如 macOS 的 /bin/sh)调起，
# 自动改用 bash 重新执行，避免 "syntax error near unexpected token `<'" 之类报错。
if [ -z "${BASH_VERSION:-}" ] || shopt -qo posix 2>/dev/null; then
    exec bash "$0" "$@"
fi

set -u
# 注意: 不开 -e，避免单个 case 失败导致后续 case 不执行；最终通过 summary 汇总

# -----------------------------------------------------------------------------
# Case 注册区（单一数据源，正式/快速默认套件与编排并行分类共用一套）
#   每行: "序号_名称   <正式默认>  <快速默认>  <编排并行>"   (1=启用 0=禁用)
#   - <正式默认>: run_tests.sh 默认(baseline)是否跑
#   - <快速默认>: run_tests.sh --quick / run_quick_tests.sh 默认(baseline)是否跑
#   - <编排并行>: run_orchestrate.sh 阶段二是否按并行盘 round-robin 打散执行
#   顺序即执行顺序。想临时禁用某 case: 把对应列改 0，或在行首加 # 注释整行。
#   注: 12/25 正式模式耗时以天计故默认关，快速模式每 case 仅 10s 故默认开；
#       08/13/22/26-31 需手动准备或超长，两模式默认都关(可用 --suite full 或显式指定强跑)。
# -----------------------------------------------------------------------------
CASE_REGISTRY=(
    # 名称                                  
    # --------------------
    "01_seq_read                            1    1    0" 
    "02_rand_read                           1    1    0" 
    "03_seq_read_with_bg_randread_rs4048    1    1    0" 
    "04_seq_read_with_bg_randread_rs16k     1    1    0" 
    "05_rand_read_with_bgwrite              1    1    0" 
    "06_small_write_large_read              1    1    0" 
    "07_rand_write                          1    1    0" 
    "08_rand_write_1gbps                    1    1    0" 
    "09_overlap_write_amp                   1    1    0" 
    "10_low_pressure_rw_qos_nogc            1    1    0" 
    "11_heavy_bg_rw_read_qos                1    1    0" 
    # --------------------
    # "12_gc_waf_trim1                        0    0    0" 
    "13_gc_waf_trim0                        1    1    1" 
    "14_gc_rand_read_qos                    1    1    1" 
    "15_gc_rand_write_qos                   1    1    1" 
    "16_gc_read_stability                   1    1    1" 
    # --------------------
    "17_read_disturb_s1                     1    1    0" 
    "18_read_disturb_s2                     1    1    0" 
    "19_read_disturb_s3                     1    1    0" 
    "20_read_disturb_s4                     1    1    0" 
    "21_read_disturb_s5                     1    1    0" 
    "22_data_retention                      0    0    0" 
    "23_burst_read_qos                      1    1    0" 
    "24_hotspot_read_disturb                1    1    0" 
    "32_gc_mixed_rw_with_small_io_probe_1_10 1    0    1"
    "33_gc_mixed_rw_with_small_io_probe_1_8  1    0    1"
    "34_gc_mixed_rw_with_small_io_probe_1_4  1    0    1"
    "35_gc_mixed_rw_with_small_io_probe_1_3  1    0    1"
)

# baseline_cases <正式|快速>: 从单一注册表按模式取默认启用的 case 名
#   参数为 "quick" 时取第 3 列，否则取第 2 列
baseline_cases() {
    local mode="${1:-full}" col=2
    [ "${mode}" = "quick" ] && col=3
    local entry name flag
    for entry in "${CASE_REGISTRY[@]}"; do
        # 去掉行内注释(#后内容)
        entry="${entry%%#*}"
        name=$(printf '%s\n' "${entry}" | awk '{print $1}')
        flag=$(printf '%s\n' "${entry}" | awk -v c="${col}" '{print $c}')
        [ -n "${name}" ] && [ "${flag}" = "1" ] && printf '%s\n' "${name}"
    done
}

# orchestrate_parallel_cases: 从单一注册表取 run_orchestrate.sh 阶段二并行 case
orchestrate_parallel_cases() {
    local entry name flag
    for entry in "${CASE_REGISTRY[@]}"; do
        entry="${entry%%#*}"
        name=$(printf '%s\n' "${entry}" | awk '{print $1}')
        flag=$(printf '%s\n' "${entry}" | awk '{print $4}')
        [ -n "${name}" ] && [ "${flag}" = "1" ] && printf '%s\n' "${name}"
    done
}

# -----------------------------------------------------------------------------
# 路径定位
# -----------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CASE_DIR="${SCRIPT_DIR}/test_script"

# -----------------------------------------------------------------------------
# 通用函数库 & 配置（存在才 source；perf_lib.sh 提供 round_mul，须在 test.conf 之前）
# -----------------------------------------------------------------------------
[ -f "${SCRIPT_DIR}/lib/perf_lib.sh" ] && source "${SCRIPT_DIR}/lib/perf_lib.sh"
# 先 disk.conf(含 CAPACITY_GB 等厂家资源信息)，再 test.conf(水位换算依赖 CAPACITY_GB)
[ -f "${SCRIPT_DIR}/config/disk.conf" ] && source "${SCRIPT_DIR}/config/disk.conf"
case "${CAPACITY_GB:-}" in ''|*[!0-9]*) CAPACITY_GB=7680 ;; esac
[ -f "${SCRIPT_DIR}/config/test.conf" ] && source "${SCRIPT_DIR}/config/test.conf"
: "${CAPACITY_GB:=7680}"
: "${DEFAULT_SUITE:=baseline}"
: "${CONTINUE_ON_FAIL:=0}"
export CONTINUE_ON_FAIL


# -----------------------------------------------------------------------------
# 采集硬盘基础信息并 dump 到结果目录（盘此刻需绑在 nvme 驱动上）
# 参数: <sysfs_bdf> <nvme_dev(如 nvme0)> <输出文件> [driver日志]
# -----------------------------------------------------------------------------
collect_device_info() {
    local sbdf="$1" ndev="$2" out="$3" logt="${4:-/dev/null}"
    local ctrl="/dev/${ndev}" ns="/dev/${ndev}n1"
    {
        echo "=========================================================="
        echo " 硬盘基础信息 (测试前采集)"
        echo " 采集时间:                  $(date)"
        echo " 设备(recordstoreperf BDF): ${DEVICE}"
        echo " 设备(sysfs BDF):           ${sbdf}"
        echo " 内核 NVMe 设备:            ${ctrl} / ${ns}"
        echo " 主机:                      $(hostname 2>/dev/null || echo -)"
        echo " 内核:                      $(uname -r 2>/dev/null || echo -)"
        echo "=========================================================="
        echo
        if command -v blockdev >/dev/null 2>&1 && [ -b "${ns}" ]; then
            local b
            b=$(blockdev --getsize64 "${ns}" 2>/dev/null || echo "")
            if [ -n "${b}" ] && [ "${b}" -gt 0 ] 2>/dev/null; then
                echo "容量: ${b} 字节 (约 $(( b / 1000000000 )) GB / $(( b / 1073741824 )) GiB)"
                echo
            fi
        fi
        if command -v nvme >/dev/null 2>&1; then
            echo "----- nvme id-ctrl (型号/序列号/固件/总容量) -----"
            nvme id-ctrl "${ctrl}" 2>&1 || true
            echo
            echo "----- nvme id-ns (命名空间大小 / LBA 格式) -----"
            nvme id-ns "${ns}" 2>&1 || true
            echo
            echo "----- nvme smart-log (健康/温度/磨损/累计读写) -----"
            nvme smart-log "${ctrl}" 2>&1 || true
            echo
            echo "----- nvme list -----"
            nvme list 2>&1 || true
            echo
        else
            echo "(未找到 nvme-cli，跳过 nvme 信息采集)"
            echo
        fi
        if command -v lspci >/dev/null 2>&1; then
            echo "----- lspci -s ${sbdf} -vvv (PCIe 链路速率/宽度/厂商) -----"
            lspci -s "${sbdf}" -vvv 2>&1 || true
            echo
        fi
    } > "${out}" 2>&1
    echo " [信息采集] 硬盘基础信息已保存 -> ${out}" | tee -a "${logt}"
}

collect_cpu_numa_info() {
    local out="$1" logt="${2:-/dev/null}" d sysfs_bdf node_file
    {
        echo "=========================================================="
        echo " CPU / NUMA 信息 (测试前采集)"
        echo " 采集时间:       $(date)"
        echo " 主机:           $(hostname 2>/dev/null || echo -)"
        echo " 内核:           $(uname -r 2>/dev/null || echo -)"
        echo " NUMA_MODE:      ${NUMA_MODE:-off}"
        echo " SERIAL_DISK:    ${SERIAL_DISK:-}"
        echo " SERIAL_CPU:     ${SERIAL_CPU:-}"
        echo " SERIAL_IO_THREAD_CPU: ${SERIAL_IO_THREAD_CPU:-}"
        echo " PARALLEL_DISKS: ${PARALLEL_DISKS:-}"
        echo " PARALLEL_CPUS:  ${PARALLEL_CPUS:-}"
        echo " PARALLEL_IO_THREAD_CPUS: ${PARALLEL_IO_THREAD_CPUS:-}"
        echo "=========================================================="
        echo
        if command -v lscpu >/dev/null 2>&1; then
            echo "----- lscpu -----"
            lscpu 2>&1 || true
            echo
            echo "----- lscpu -e=CPU,NODE,SOCKET,CORE,ONLINE -----"
            lscpu -e=CPU,NODE,SOCKET,CORE,ONLINE 2>&1 || true
            echo
        else
            echo "(未找到 lscpu，跳过 CPU 拓扑采集)"
            echo
        fi
        if command -v numactl >/dev/null 2>&1; then
            echo "----- numactl -H -----"
            numactl -H 2>&1 || true
            echo
        else
            echo "(未找到 numactl，跳过 numactl -H)"
            echo
        fi
        echo "----- 参测盘 BDF -> numa_node -----"
        for d in ${SERIAL_DISK:-} ${PARALLEL_DISKS:-}; do
            [ -n "${d}" ] || continue
            sysfs_bdf=$(echo "${d}" | sed 's/\.\([0-9]\)[0-9]$/.\1/')
            node_file="/sys/bus/pci/devices/${sysfs_bdf}/numa_node"
            if [ -r "${node_file}" ]; then
                echo "${d} (${sysfs_bdf}) numa_node=$(cat "${node_file}" 2>/dev/null)"
            else
                echo "${d} (${sysfs_bdf}) numa_node=<unknown>"
            fi
        done
        echo
        echo "----- /sys/devices/system/node -----"
        ls -ld /sys/devices/system/node/node[0-9]* 2>&1 || true
    } > "${out}" 2>&1
    echo " [信息采集] CPU/NUMA 信息已保存 -> ${out}" | tee -a "${logt}"
}

# -----------------------------------------------------------------------------
# LBA Format 准备函数: 每个 case 执行前调用
# 流程: 解绑 uio → 绑 nvme → 找到盘符 → format -l 2 → 解绑 nvme → 绑回 uio
# -----------------------------------------------------------------------------
prepare_device_format() {
    local device="$1"
    local log_target="${2:-/dev/null}"

    # 将 recordstoreperf 格式的 BDF (如 0000:65:00.00) 转为 sysfs 格式 (0000:65:00.0)
    local sysfs_bdf
    sysfs_bdf=$(echo "$device" | sed 's/\.\([0-9]\)[0-9]$/.\1/')
    if [ ! -d "/sys/bus/pci/devices/${sysfs_bdf}" ]; then
        sysfs_bdf="$device"  # fallback: 原值
    fi

    echo " [LBA Format] 设备: ${sysfs_bdf}" | tee -a "${log_target}"

    # Step 1: 解绑 uio_pci_generic
    if [ -e "/sys/bus/pci/devices/${sysfs_bdf}/driver" ]; then
        local cur_drv
        cur_drv=$(basename "$(readlink /sys/bus/pci/devices/${sysfs_bdf}/driver)")
        if [ "${cur_drv}" != "nvme" ]; then
            echo "${sysfs_bdf}" > "/sys/bus/pci/devices/${sysfs_bdf}/driver/unbind" 2>/dev/null || true
        fi
    fi

    # Step 2: 绑回内核 nvme 驱动
    modprobe nvme 2>/dev/null || true
    local ven_dev_id
    ven_dev_id=$(lspci -n -s "${sysfs_bdf}" | cut -d' ' -f3 | sed 's/:/ /')
    echo "${ven_dev_id}" > /sys/bus/pci/drivers/nvme/new_id 2>/dev/null || true
    echo "${sysfs_bdf}" > /sys/bus/pci/drivers/nvme/bind 2>/dev/null || true
    sleep 2

    # Step 3: 根据 BDF 确定 nvme 盘符 (nvme0, nvme1, ...)
    local nvme_dev=""
    if [ -d "/sys/bus/pci/devices/${sysfs_bdf}/nvme" ]; then
        nvme_dev=$(ls "/sys/bus/pci/devices/${sysfs_bdf}/nvme/" 2>/dev/null | head -1)
    fi

    if [ -z "${nvme_dev}" ]; then
        echo " [LBA Format] 错误: 无法找到 ${sysfs_bdf} 对应的 nvme 设备" | tee -a "${log_target}"
        # 尝试切回 uio
        echo "${sysfs_bdf}" > /sys/bus/pci/drivers/nvme/unbind 2>/dev/null || true
        echo "${ven_dev_id}" > /sys/bus/pci/drivers/uio_pci_generic/new_id 2>/dev/null || true
        echo "${sysfs_bdf}" > /sys/bus/pci/drivers/uio_pci_generic/bind 2>/dev/null || true
        return 1
    fi

    # Step 3.5: 探测盘容量(十进制GB) —— 盘此刻绑在 nvme，可读块设备大小
    # 仅当 config 未显式指定 CAPACITY_GB(=auto) 时才用探测值覆盖
    if command -v blockdev >/dev/null 2>&1 && [ -b "/dev/${nvme_dev}n1" ]; then
        local _cap_bytes
        _cap_bytes=$(blockdev --getsize64 "/dev/${nvme_dev}n1" 2>/dev/null || echo "")
        if [ -n "${_cap_bytes}" ] && [ "${_cap_bytes}" -gt 0 ] 2>/dev/null; then
            PREPARED_CAP_GB=$(( _cap_bytes / 1000000000 ))
            echo " [容量探测] ${sysfs_bdf}: ${PREPARED_CAP_GB} GB (十进制)" | tee -a "${log_target}"
        fi
    fi

    # Step 3.6: 首次进入时采集硬盘基础信息(盘此刻在 nvme)，只采集一次
    if [ -n "${DEVICE_INFO_FILE:-}" ] && [ "${DEVICE_INFO_COLLECTED:-0}" != "1" ]; then
        collect_device_info "${sysfs_bdf}" "${nvme_dev}" "${DEVICE_INFO_FILE}" "${log_target}"
        if [ -n "${CPU_NUMA_INFO_FILE:-}" ] && [ "${CPU_NUMA_INFO_COLLECTED:-0}" != "1" ]; then
            collect_cpu_numa_info "${CPU_NUMA_INFO_FILE}" "${log_target}"
        fi
        # env_check 巡检快照(此刻盘在 nvme，可正确读出 LBA 格式判定)
        if [ -x "${SCRIPT_DIR}/env_check.sh" ]; then
            bash "${SCRIPT_DIR}/env_check.sh" "${sysfs_bdf}" > "${ENV_CHECK_FILE}" 2>&1 || true
            echo " [信息采集] env_check 巡检快照已保存 -> ${ENV_CHECK_FILE}" | tee -a "${log_target}"
        fi
        # 盘顶层各存一份最新，便于按盘直接查看(不用进时间戳子目录)
        mkdir -p "${DISK_DIR}" 2>/dev/null || true
        cp -f "${DEVICE_INFO_FILE}" "${DISK_DIR}/device_info.txt" 2>/dev/null || true
        [ -f "${CPU_NUMA_INFO_FILE}" ] && cp -f "${CPU_NUMA_INFO_FILE}" "${DISK_DIR}/cpu_numa_info.txt" 2>/dev/null || true
        [ -f "${ENV_CHECK_FILE}" ] && cp -f "${ENV_CHECK_FILE}" "${DISK_DIR}/env_check.txt" 2>/dev/null || true
        DEVICE_INFO_COLLECTED=1
        CPU_NUMA_INFO_COLLECTED=1
    fi

    # Step 4: 查询支持的 LBA Format, 找到 ms:0 + lbads:12 (4096 bytes) 的序号
    echo " [LBA Format] 查询 /dev/${nvme_dev}n1 支持的 LBA 格式..." | tee -a "${log_target}"
    local lba_idx=""
    local id_ns_output
    id_ns_output=$(nvme id-ns "/dev/${nvme_dev}n1" 2>&1)
    echo "${id_ns_output}" >> "${log_target}"

    # 解析格式: "lbaf  N : ms:0   lbads:12  rp:0xN"
    # ms:0 = Metadata Size 0, lbads:12 = 2^12 = 4096 bytes
    while IFS= read -r line; do
        if echo "${line}" | grep -q 'ms:0' && echo "${line}" | grep -q 'lbads:12'; then
            lba_idx=$(echo "${line}" | grep -oP 'lbaf\s+\K[0-9]+')
            break
        fi
    done <<< "${id_ns_output}"

    if [ -z "${lba_idx}" ]; then
        echo " [LBA Format] 错误: 未找到 ms:0 + lbads:12 (4096B) 的 LBA Format" | tee -a "${log_target}"
        echo " [LBA Format] 支持的格式如下:" | tee -a "${log_target}"
        echo "${id_ns_output}" | grep 'lbaf' | tee -a "${log_target}"
        # 切回 uio
        echo "${sysfs_bdf}" > /sys/bus/pci/drivers/nvme/unbind 2>/dev/null || true
        echo "${ven_dev_id}" > /sys/bus/pci/drivers/uio_pci_generic/new_id 2>/dev/null || true
        echo "${sysfs_bdf}" > /sys/bus/pci/drivers/uio_pci_generic/bind 2>/dev/null || true
        return 1
    fi

    echo " [LBA Format] 找到目标格式: lbaf ${lba_idx} (ms:0, lbads:12 = 4096B)" | tee -a "${log_target}"
    echo " [LBA Format] nvme format /dev/${nvme_dev}n1 -l ${lba_idx}" | tee -a "${log_target}"
    # 使用 yes 管道自动确认, 兼容不支持 --force 的旧版 nvme-cli
    yes | nvme format "/dev/${nvme_dev}n1" -l "${lba_idx}" 2>&1 | tee -a "${log_target}"
    # 管道为 yes(0) | nvme format(1) | tee(2), 取 [1] 是 nvme format 的退出码
    # （yes 常因 SIGPIPE 退出为 141, 不代表 format 失败）
    local fmt_rc=${PIPESTATUS[1]}
    if [ "${fmt_rc}" -ne 0 ]; then
        echo " [LBA Format] 警告: format 返回 rc=${fmt_rc}" | tee -a "${log_target}"
    fi
    sleep 1

    # Step 5: 解绑 nvme, 绑回 uio_pci_generic
    echo "${sysfs_bdf}" > /sys/bus/pci/drivers/nvme/unbind 2>/dev/null || true
    sleep 1
    modprobe uio_pci_generic 2>/dev/null || true
    echo "${ven_dev_id}" > /sys/bus/pci/drivers/uio_pci_generic/new_id 2>/dev/null || true
    echo "${sysfs_bdf}" > /sys/bus/pci/drivers/uio_pci_generic/bind 2>/dev/null || true

    echo " [LBA Format] 完成, 设备已切回 uio_pci_generic" | tee -a "${log_target}"
    return 0
}

# -----------------------------------------------------------------------------
# 套件定义: smoke=少量冒烟 / baseline=CASE_REGISTRY 中当前模式默认启用的 case /
#           full=对应 case 目录下全部 NN_*.sh
# -----------------------------------------------------------------------------
resolve_suite_cases() {
    case "${1}" in
        smoke)
            printf '%s\n' 01_seq_read 02_rand_read 07_rand_write \
                          10_low_pressure_rw_qos_nogc 17_read_disturb_s1 ;;
        full)
            local f
            for f in "${CASE_DIR}"/[0-9]*.sh; do
                [ -e "${f}" ] || continue
                local case_name
                case_name=$(basename "${f}" .sh)
                case "${case_name}" in
                    32_gc_mixed_rw_with_io_probe_bw_*) continue ;;          # 历史参考命令，不是框架 case
                esac
                printf '%s\n' "${case_name}"
            done ;;
        baseline|*)
            if [ "${QUICK:-0}" = "1" ]; then
                baseline_cases quick
            else
                baseline_cases full
            fi ;;
    esac
}

# -----------------------------------------------------------------------------
# 参数解析
#   sudo ./run_tests.sh <bdf> [cases...] [--quick] [--suite s] [--resume] [--rerun-failed] [--dry-run]
# -----------------------------------------------------------------------------
DEVICE=""
SUITE="${DEFAULT_SUITE}"
RESUME=0
RERUN_FAILED=0
DRY_RUN=0
QUICK=0
DO_LIST=0
DO_LIST_PARALLEL=0
declare -a EXTRA_CASES=()

while [ $# -gt 0 ]; do
    case "$1" in
        --quick)        QUICK=1 ;;
        --resume)       RESUME=1 ;;
        --rerun-failed) RERUN_FAILED=1 ;;
        --dry-run)      DRY_RUN=1 ;;
        --list|-l)      DO_LIST=1 ;;
        --list-parallel) DO_LIST_PARALLEL=1 ;;
        --suite)        shift; SUITE="${1:-baseline}" ;;
        --suite=*)      SUITE="${1#*=}" ;;
        -h|--help)
            echo "用法: sudo ./run_tests.sh <deviceId> [case ...] [选项]"
            echo "选项:"
            echo "  --quick                      快速验证: 每 case 仅 1 组合、runtime=10s (test_script_quick/)"
            echo "  --suite smoke|baseline|full  选择执行套件 (默认 ${DEFAULT_SUITE})"
            echo "  --resume                     跳过上次已完成(FINISHED/PASS)的 case，续跑其余"
            echo "  --rerun-failed               仅重跑上次 FAIL 的 case"
            echo "  --dry-run                    只打印将执行的命令，不切驱动、不真跑"
            echo "  --list                       列出 baseline 套件 case"
            echo "  --list-parallel              列出 run_orchestrate 阶段二并行 case"
            exit 0 ;;
        -*) echo "错误: 未知选项 '$1' (见 --help)"; exit 2 ;;
        *)  if [ -z "${DEVICE}" ]; then DEVICE="$1"; else EXTRA_CASES+=("$1"); fi ;;
    esac
    shift
done

# --quick: 切换到快速验证的 case 目录与结果目录前缀
if [ "${QUICK}" = "1" ]; then
    CASE_DIR="${SCRIPT_DIR}/test_script_quick"
    RUN_PREFIX="quick_"
    RESULT_PREFIX="quick_"
    RUN_LABEL="快速验证"
else
    RUN_PREFIX="run_"
    RESULT_PREFIX="run_"
    RUN_LABEL="单盘性能测试"
fi
if [ "${DRY_RUN}" = "1" ]; then
    if [ "${QUICK}" = "1" ]; then
        RESULT_PREFIX="dryrun_quick_"
    else
        RESULT_PREFIX="dryrun_run_"
    fi
fi

# --list: 打印当前模式的 baseline case 后退出（可与 --quick 组合，无需设备号）
if [ "${DO_LIST}" = "1" ]; then
    echo "${RUN_LABEL} baseline 套件 Case 列表 (位于 ${CASE_DIR}):"
    echo "----------------------------------------------------------"
    resolve_suite_cases baseline | sed 's/^/  /'
    echo "----------------------------------------------------------"
    echo "full 套件含 ${CASE_DIR} 下全部 case。"
    exit 0
fi

# --list-parallel: 打印 run_orchestrate 阶段二并行 case 后退出（无表头，供脚本消费）
if [ "${DO_LIST_PARALLEL}" = "1" ]; then
    orchestrate_parallel_cases
    exit 0
fi

if [ -z "${DEVICE}" ]; then
    echo "错误: 请提供设备号，例如: sudo ./run_tests.sh 0000:87:00.00"
    echo "可使用 ./run_tests.sh --list 查看所有可执行 case，或 --help 查看选项"
    exit 1
fi

# 接受系统/sysfs BDF(0000:87:00.0)，自动补零为 recordstoreperf 格式(0000:87:00.00)
if declare -f to_perf_bdf >/dev/null 2>&1; then
    DEVICE="$(to_perf_bdf "${DEVICE}")"
fi

pid_alive() {   # <pid>
    local pid="$1"
    [ -n "${pid}" ] || return 1
    kill -0 "${pid}" >/dev/null 2>&1
}

read_orchestrate_lock_pid() {
    local info="${SCRIPT_DIR}/results/.orchestrate.lock/info"
    [ -f "${info}" ] || return 1
    sed -n 's/^PID=//p' "${info}" | head -1
}

print_orchestrate_lock_info() {
    local info="${SCRIPT_DIR}/results/.orchestrate.lock/info"
    [ -f "${info}" ] && sed 's/^/  /' "${info}"
}

active_local_test_processes() {
    if command -v pgrep >/dev/null 2>&1; then
        pgrep -af 'run_tests.sh|recordstoreperf' 2>/dev/null \
            | awk -v self="$$" -v root="${SCRIPT_DIR}" '$1 != self && index($0, root) > 0'
    else
        ps -eo pid,args 2>/dev/null \
            | awk -v self="$$" -v root="${SCRIPT_DIR}" '$1 != self && ($0 ~ /run_tests\.sh|recordstoreperf/) && index($0, root) > 0'
    fi
}

guard_manual_rerun_during_orchestrate() {
    local lock_dir="${SCRIPT_DIR}/results/.orchestrate.lock" pid active
    [ "${DRY_RUN}" = "1" ] && return 0
    [ "${ORCHESTRATE_CHILD:-0}" = "1" ] && return 0
    { [ "${RESUME}" = "1" ] || [ "${RERUN_FAILED}" = "1" ]; } || return 0
    [ -d "${lock_dir}" ] || return 0

    pid=$(read_orchestrate_lock_pid || true)
    if pid_alive "${pid}"; then
        echo "[FAIL] 检测到 run_orchestrate 仍在运行，禁止手动执行 --resume/--rerun-failed"
        echo "锁目录: ${lock_dir}"
        print_orchestrate_lock_info
        echo
        echo "多盘并行测试时，请等待上一轮 run_orchestrate 完全退出后再续跑/重跑失败 case。"
        exit 2
    fi

    active=$(active_local_test_processes)
    if [ -n "${active}" ]; then
        echo "[FAIL] 检测到 stale orchestrate 锁，但本工具目录下仍有测试进程在运行"
        echo "锁目录: ${lock_dir}"
        print_orchestrate_lock_info
        echo "仍在运行的测试进程:"
        printf '%s\n' "${active}" | sed 's/^/  /'
        echo
        echo "请等待这些进程退出，或人工确认并停止后再执行 --resume/--rerun-failed。"
        exit 2
    fi

    echo "[WARN] 发现 stale orchestrate 锁(PID=${pid:-未知} 已不存在)，忽略该锁继续执行"
}

guard_manual_rerun_during_orchestrate

# 上次运行结果目录（供 --resume / --rerun-failed 读取 results.tsv；按模式前缀区分）
LATEST_DIR=""
LATEST_LINK="${SCRIPT_DIR}/results/${DEVICE}/latest"
[ "${QUICK}" = "1" ] && LATEST_LINK="${SCRIPT_DIR}/results/${DEVICE}/quick_latest"
if [ -L "${LATEST_LINK}" ] && [ "$(readlink "${LATEST_LINK}" 2>/dev/null || true)" = "${LATEST_LINK}" ]; then
    rm -f "${LATEST_LINK}" 2>/dev/null || true
fi
if declare -f find_latest_run_dir >/dev/null 2>&1; then
    LATEST_DIR=$(find_latest_run_dir "${SCRIPT_DIR}/results/${DEVICE}" "${RUN_PREFIX}" || true)
fi

# completed_status <status>：兼容新旧结果文件。当前写 FINISHED，旧结果可能写 PASS。
completed_status() {
    case "$1" in
        FINISHED|PASS) return 0 ;;
        *) return 1 ;;
    esac
}

# 组装待执行 case 列表
#   候选来源(优先级): 显式指定 > --rerun-failed(上次FAIL) > 套件
#   再叠加 --resume: 从候选里去掉上次已完成(FINISHED/PASS)的 case(与显式/套件均可组合；--rerun-failed 不叠加)
declare -a CAND=()
if [ "${#EXTRA_CASES[@]}" -gt 0 ]; then
    CAND=("${EXTRA_CASES[@]}")
elif [ "${RERUN_FAILED}" = "1" ]; then
    if [ -z "${LATEST_DIR}" ] || [ ! -f "${LATEST_DIR}/results.tsv" ]; then
        echo "错误: 找不到上次运行结果 (${SCRIPT_DIR}/results/${DEVICE}/${RUN_PREFIX}*/results.tsv)，无法 --rerun-failed"
        exit 2
    fi
    while IFS=$'\t' read -r c s _; do
        [ "${s}" = "FAIL" ] && CAND+=("${c}")
    done < "${LATEST_DIR}/results.tsv"
    if [ "${#CAND[@]}" -eq 0 ]; then
        echo "上次运行 (${LATEST_DIR}) 没有失败 case，无需重跑。"
        exit 0
    fi
else
    while IFS= read -r c; do
        [ -n "${c}" ] && CAND+=("${c}")
    done < <(resolve_suite_cases "${SUITE}")
fi

# --resume 过滤(跳过上次已完成 FINISHED/PASS)；--rerun-failed 时不过滤
declare -a SELECTED_CASES=()
if [ "${RESUME}" = "1" ] && [ "${RERUN_FAILED}" != "1" ]; then
    COMPLETED_CASES=" "
    if [ -n "${LATEST_DIR}" ] && [ -f "${LATEST_DIR}/results.tsv" ]; then
        while IFS=$'\t' read -r c s _; do
            completed_status "${s}" && COMPLETED_CASES="${COMPLETED_CASES}${c} "
        done < "${LATEST_DIR}/results.tsv"
    fi
    for c in ${CAND[@]+"${CAND[@]}"}; do
        [ "${COMPLETED_CASES}" != "${COMPLETED_CASES/ ${c} / }" ] && continue   # 已完成，跳过
        SELECTED_CASES+=("${c}")
    done
else
    SELECTED_CASES=(${CAND[@]+"${CAND[@]}"})
fi

if [ "${#SELECTED_CASES[@]}" -eq 0 ]; then
    echo "没有需要执行的 case（可能已全部完成 FINISHED/PASS 或套件为空）。"
    [ -n "${LATEST_DIR}" ] && echo "最近结果目录: ${LATEST_DIR}"
    exit 0
fi

# -----------------------------------------------------------------------------
# 全局结果目录
#   --resume(非 dry-run)且存在上次目录时：原地续测——复用上次目录，保留已完成结果，
#   不新建目录；下面会清掉将重跑 case 的旧记录/旧产物再续跑。
# -----------------------------------------------------------------------------
RESUME_IN_PLACE=0
if [ "${RESUME}" = "1" ] && [ "${DRY_RUN}" != "1" ] && [ -n "${LATEST_DIR}" ] && [ -d "${LATEST_DIR}" ]; then
    RUN_RESULT_DIR="${LATEST_DIR}"
    TIMESTAMP="$(basename "${RUN_RESULT_DIR}" | sed "s/^${RUN_PREFIX}//")"
    RESUME_IN_PLACE=1
else
    TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    RUN_RESULT_DIR="${SCRIPT_DIR}/results/${DEVICE}/${RESULT_PREFIX}${TIMESTAMP}"
fi
mkdir -p "${RUN_RESULT_DIR}"
SUMMARY_FILE="${RUN_RESULT_DIR}/summary.txt"
DRIVER_LOG="${RUN_RESULT_DIR}/driver.log"
# 测试前采集的硬盘基础信息落点(由 prepare_device_format 首次调用时写入; DRY-RUN 不采集)
DEVICE_INFO_FILE="${RUN_RESULT_DIR}/device_info.txt"
ENV_CHECK_FILE="${RUN_RESULT_DIR}/env_check.txt"   # env_check 巡检快照(此盘)
CPU_NUMA_INFO_FILE="${RUN_RESULT_DIR}/cpu_numa_info.txt"
DISK_DIR="${SCRIPT_DIR}/results/${DEVICE}"          # 盘顶层目录(存一份最新，便于按盘查看)
DEVICE_INFO_COLLECTED=0
CPU_NUMA_INFO_COLLECTED=0
# 执行进展文件(便于随时查看该盘当前跑到哪个 case)：run 目录 + 盘顶层各一份
PROGRESS_FILE="${RUN_RESULT_DIR}/progress.txt"
# 本次运行的 recordstoreperf 工作目录。每盘每次 run 只复制一份二进制；
# 该盘调度到的所有 case 都从这里启动，recordstoreperf.LOG* 也集中落在这里。
RUN_WORK_DIR="${RUN_RESULT_DIR}/workdir"
PERF_PID_REGISTRY="${SCRIPT_DIR}/results/.running_pids.tsv"
export PERF_PID_REGISTRY

RUN_TESTS_PID_REGISTERED=0
register_run_tests_pid() {
    [ "${DRY_RUN}" = "1" ] && return 0
    declare -f perf_pid_registry_start >/dev/null 2>&1 || return 0
    perf_pid_registry_start "${PERF_PID_REGISTRY}" "$$" "${PPID:-0}" "run_tests" "${DEVICE}" "${RUN_RESULT_DIR}" "-" "$0 ${DEVICE} ${SELECTED_CASES[*]}"
    RUN_TESTS_PID_REGISTERED=1
}

unregister_run_tests_pid() {
    [ "${RUN_TESTS_PID_REGISTERED}" = "1" ] || return 0
    declare -f perf_pid_registry_end >/dev/null 2>&1 || return 0
    perf_pid_registry_end "${PERF_PID_REGISTRY}" "$$" "${PPID:-0}" "run_tests" "${DEVICE}" "${RUN_RESULT_DIR}" "-" "$0 ${DEVICE} ${SELECTED_CASES[*]}"
}

run_tests_on_exit() {
    local rc=$?
    unregister_run_tests_pid
    exit "${rc}"
}
trap run_tests_on_exit EXIT
register_run_tests_pid

# update_progress <当前状态行>：重写进展文件(当前 case + 已完成明细)
update_progress() {
    [ "${DRY_RUN}" = "1" ] && return 0
    {
        echo "设备:   ${DEVICE}"
        echo "模式:   ${RUN_LABEL} / 套件 ${SUITE}"
        echo "更新于: $(date '+%F %T')"
        echo "$1"
        echo "----- 已完成 (case  结果  耗时s) -----"
        [ -f "${RESULTS_TSV}" ] && cat "${RESULTS_TSV}" 2>/dev/null
    } > "${PROGRESS_FILE}" 2>/dev/null || true
    cp -f "${PROGRESS_FILE}" "${DISK_DIR}/progress.txt" 2>/dev/null || true
}

rerun_hugepage_worker_count() {
    local count=0 d norm seen=""
    for d in ${SERIAL_DISK:-} ${PARALLEL_DISKS:-}; do
        [ -n "${d}" ] || continue
        norm=$(printf '%s\n' "${d}" | sed 's/\.\([0-9]\)[0-9]$/.\1/')
        case " ${seen} " in
            *" ${norm} "*) ;;
            *)
                seen="${seen} ${norm}"
                count=$((count + 1))
                ;;
        esac
    done
    [ "${count}" -gt 0 ] 2>/dev/null || count=1
    printf '%s\n' "${count}"
}

rerun_hugepage_target_pages() {
    local count pages pages_per_worker=1024
    count=$(rerun_hugepage_worker_count)
    pages=$((pages_per_worker * count))
    printf '%s\n' "${pages}"
}

hugetlbfs_mounted_for_rerun() {
    mount 2>/dev/null | awk '$3 == "/dev/hugepages" && $5 == "hugetlbfs" { found = 1 } END { exit(found ? 0 : 1) }'
}

list_stale_hugepage_files_for_rerun() {
    [ -d /dev/hugepages ] || return 0
    find /dev/hugepages -maxdepth 1 -type f -name 'spdk*map_*' 2>/dev/null | sort
}

hugepage_file_users_for_rerun() {
    local file="$1" maps pid cmd
    [ -n "${file}" ] || return 0
    for maps in /proc/[0-9]*/maps; do
        [ -r "${maps}" ] || continue
        if grep -F -- "${file}" "${maps}" >/dev/null 2>&1; then
            pid="${maps#/proc/}"
            pid="${pid%%/*}"
            cmd=$(tr '\0' ' ' < "/proc/${pid}/cmdline" 2>/dev/null)
            [ -n "${cmd}" ] || cmd=$(ps -p "${pid}" -o comm= 2>/dev/null || true)
            printf '%s\t%s\n' "${pid}" "${cmd:-<unknown>}"
        fi
    done
}

collect_inuse_stale_hugepage_files_for_rerun() {
    local maps
    for maps in /proc/[0-9]*/maps; do
        [ -r "${maps}" ] || continue
        awk '
        {
            for (i = 6; i <= NF; i++) {
                if ($i ~ /^\/dev\/hugepages\/spdk.*map_/) {
                    print $i
                }
            }
        }' "${maps}" 2>/dev/null
    done | sort -u
}

list_unused_stale_hugepage_files_for_rerun() {
    local f inuse
    inuse=$(collect_inuse_stale_hugepage_files_for_rerun)
    while IFS= read -r f; do
        [ -n "${f}" ] || continue
        if ! printf '%s\n' "${inuse}" | grep -Fx -- "${f}" >/dev/null 2>&1; then
            printf '%s\n' "${f}"
        fi
    done <<EOF
$(list_stale_hugepage_files_for_rerun)
EOF
}

list_inuse_stale_hugepage_files_for_rerun() {
    local f inuse
    inuse=$(collect_inuse_stale_hugepage_files_for_rerun)
    while IFS= read -r f; do
        [ -n "${f}" ] || continue
        if printf '%s\n' "${inuse}" | grep -Fx -- "${f}" >/dev/null 2>&1; then
            printf '%s\n' "${f}"
        fi
    done <<EOF
$(list_stale_hugepage_files_for_rerun)
EOF
}

count_stale_hugepage_files_for_rerun() {
    local mode="$1" list
    case "${mode}" in
        unused) list=$(list_unused_stale_hugepage_files_for_rerun) ;;
        inuse)  list=$(list_inuse_stale_hugepage_files_for_rerun) ;;
        *)      list=$(list_stale_hugepage_files_for_rerun) ;;
    esac
    printf '%s\n' "${list}" | grep -c .
}

rerun_hugepage_precheck() {
    local workers target total free used desired_total hp_size stale unused inuse
    [ "${DRY_RUN}" = "1" ] && return 0
    { [ "${RESUME}" = "1" ] || [ "${RERUN_FAILED}" = "1" ]; } || return 0

    echo "" | tee -a "${DRIVER_LOG}"
    echo "==========================================================" | tee -a "${DRIVER_LOG}"
    echo " 重跑前 HugePages 检查" | tee -a "${DRIVER_LOG}"
    echo "==========================================================" | tee -a "${DRIVER_LOG}"

    if [ ! -f /proc/meminfo ]; then
        echo "[WARN] 无法读取 /proc/meminfo，跳过 HugePages 重跑预检" | tee -a "${DRIVER_LOG}"
        return 0
    fi

    workers=$(rerun_hugepage_worker_count)
    target=$(rerun_hugepage_target_pages)
    total=$(awk '/HugePages_Total/{print $2}' /proc/meminfo 2>/dev/null)
    free=$(awk '/HugePages_Free/{print $2}' /proc/meminfo 2>/dev/null)
    hp_size=$(awk '/Hugepagesize/{print $2, $3}' /proc/meminfo 2>/dev/null)
    used=$(( ${total:-0} - ${free:-0} ))
    [ "${used}" -lt 0 ] 2>/dev/null && used=0
    desired_total=$((used + target))

    echo "当前 HugePages: 总数 ${total:-0} / 空闲 ${free:-0} / 已用 ${used} / 每页 ${hp_size:-未知}" | tee -a "${DRIVER_LOG}"
    echo "目标空闲页数:   ${target} 页(约 $((target / 512))GB，唯一参测盘共 ${workers} 块)" | tee -a "${DRIVER_LOG}"
    echo "说明: SERIAL_DISK 可复用到 PARALLEL_DISKS；大页按唯一参测盘数计算。" | tee -a "${DRIVER_LOG}"

    if hugetlbfs_mounted_for_rerun; then
        echo "[ OK ] hugetlbfs 已挂载: /dev/hugepages" | tee -a "${DRIVER_LOG}"
    else
        echo "[WARN] hugetlbfs 未挂载，recordstoreperf 可能无法获取 hugepage 信息" | tee -a "${DRIVER_LOG}"
        echo "建议: sudo mkdir -p /dev/hugepages && sudo mount -t hugetlbfs nodev /dev/hugepages" | tee -a "${DRIVER_LOG}"
    fi

    if [ "${free:-0}" -ge "${target}" ] 2>/dev/null; then
        echo "[ OK ] HugePages 空闲满足重跑需求" | tee -a "${DRIVER_LOG}"
        return 0
    fi

    stale=$(count_stale_hugepage_files_for_rerun all)
    unused=$(count_stale_hugepage_files_for_rerun unused)
    inuse=$(count_stale_hugepage_files_for_rerun inuse)

    echo "[WARN] HugePages 空闲不足，重跑可能出现 EAL: Cannot get hugepage information" | tee -a "${DRIVER_LOG}"
    echo "疑似 SPDK/recordstoreperf 残留 hugepage 文件: ${stale} 个" | tee -a "${DRIVER_LOG}"
    echo "  未被进程映射(可清理): ${unused} 个" | tee -a "${DRIVER_LOG}"
    echo "  仍被进程使用(清理会跳过): ${inuse} 个" | tee -a "${DRIVER_LOG}"

    if [ "${unused}" -gt 0 ] 2>/dev/null; then
        echo "建议先清理未使用残留，再重跑:" | tee -a "${DRIVER_LOG}"
        echo "  sudo ./env_check.sh --clean-stale-hugepages" | tee -a "${DRIVER_LOG}"
        echo "清理逻辑会逐个检查 /proc/*/maps，只删除未被进程使用的 hugepage 文件。" | tee -a "${DRIVER_LOG}"
    fi
    echo "如清理后仍不足，补足大页:" | tee -a "${DRIVER_LOG}"
    echo "  echo ${desired_total} | sudo tee /sys/kernel/mm/hugepages/hugepages-2048kB/nr_hugepages" | tee -a "${DRIVER_LOG}"
    echo "  或运行: sudo ./env_check.sh --init-hugepages" | tee -a "${DRIVER_LOG}"
}
# 机器可读的每 case 结果 (case<TAB>FINISHED|FAIL<TAB>elapsed)，供 --resume/--rerun-failed 读取
# DRY-RUN 不写真实结果，避免污染 latest/results.tsv
if [ "${DRY_RUN}" = "1" ]; then
    RESULTS_TSV="/dev/null"
else
    RESULTS_TSV="${RUN_RESULT_DIR}/results.tsv"
    if [ "${RESUME_IN_PLACE}" = "1" ]; then
        # 原地续测: 保留已完成(FINISHED/未重跑)记录；清掉将重跑 case 的旧记录与旧产物目录
        touch "${RESULTS_TSV}"
        for c in "${SELECTED_CASES[@]}"; do
            if [ -s "${RESULTS_TSV}" ]; then
                awk -F'\t' -v c="${c}" '$1!=c' "${RESULTS_TSV}" > "${RESULTS_TSV}.tmp" 2>/dev/null \
                    && mv "${RESULTS_TSV}.tmp" "${RESULTS_TSV}"
            fi
            rm -rf "${RUN_RESULT_DIR}/cases/${c}"   # 清掉中断/失败 case 的残留组合产物(含工作目录)
        done
        echo " [续测] 复用目录 ${RUN_RESULT_DIR}，将重跑 ${#SELECTED_CASES[@]} 个未完成/失败 case" | tee -a "${DRIVER_LOG}"
    else
        : > "${RESULTS_TSV}"   # 新建运行: 清空
    fi
    # latest 软链指向本次结果目录(quick 与正式各用一个，互不覆盖)
    if [ "${QUICK}" = "1" ]; then
        rm -f "${SCRIPT_DIR}/results/${DEVICE}/quick_latest" 2>/dev/null || true
        ln -s "${RUN_RESULT_DIR}" "${SCRIPT_DIR}/results/${DEVICE}/quick_latest" 2>/dev/null || true
    else
        rm -f "${SCRIPT_DIR}/results/${DEVICE}/latest" 2>/dev/null || true
        ln -s "${RUN_RESULT_DIR}" "${SCRIPT_DIR}/results/${DEVICE}/latest" 2>/dev/null || true
    fi
fi

echo "==========================================================" | tee -a "${DRIVER_LOG}"
echo " ${RUN_LABEL}开始$( [ "${QUICK}" = 1 ] && echo ' (每 case 1 组合, runtime=10s)' )" | tee -a "${DRIVER_LOG}"
echo " 设备:        ${DEVICE}" | tee -a "${DRIVER_LOG}"
echo " 套件:        ${SUITE}$( [ "${RESUME}" = 1 ] && echo ' (--resume)'; [ "${RERUN_FAILED}" = 1 ] && echo ' (--rerun-failed)' )" | tee -a "${DRIVER_LOG}"
echo " 盘容量配置:  ${CAPACITY_GB} GB (水位换算基准，可在 config/test.conf 调整)" | tee -a "${DRIVER_LOG}"
echo " 主结果目录:  ${RUN_RESULT_DIR}" | tee -a "${DRIVER_LOG}"
echo " 待执行 case: ${#SELECTED_CASES[@]} 个 -> ${SELECTED_CASES[*]}" | tee -a "${DRIVER_LOG}"
echo " 开始时间:    $(date)" | tee -a "${DRIVER_LOG}"
if [ "${DRY_RUN}" = "1" ]; then
    echo " *** DRY-RUN 预演: 不切驱动、不真跑，仅打印各 case 将执行的命令 ***" | tee -a "${DRIVER_LOG}"
fi
echo "==========================================================" | tee -a "${DRIVER_LOG}"

export DRY_RUN
rerun_hugepage_precheck

# -----------------------------------------------------------------------------
# 大页内存 (HugePages) 手动初始化提示
# -----------------------------------------------------------------------------
# 注意: 大页内存 (HugePages) 需在测试前由人工初始化，脚本不再自动配置
# 请确保已执行:
#   mount -t hugetlbfs nodev /dev/hugepages
#   # 按唯一参测盘数分配，每份1024页/2GB
#   echo <pages> > /sys/kernel/mm/hugepages/hugepages-2048kB/nr_hugepages
#   echo never > /sys/kernel/mm/transparent_hugepage/enabled
#   echo never > /sys/kernel/mm/transparent_hugepage/defrag
# -----------------------------------------------------------------------------

# -----------------------------------------------------------------------------
# 执行 case
# -----------------------------------------------------------------------------
declare -a PASS_LIST=()
declare -a FAIL_LIST=()
declare -a SKIP_LIST=()
declare -a DRY_LIST=()
declare -a FAIL_COMBO_LIST=()

case_idx=0
total=${#SELECTED_CASES[@]}
for case_name in "${SELECTED_CASES[@]}"; do
    case_idx=$((case_idx + 1))
    case_script="${CASE_DIR}/${case_name}.sh"

    echo ""                                                       | tee -a "${DRIVER_LOG}"
    echo "##########################################################" | tee -a "${DRIVER_LOG}"
    echo "# [${case_idx}/${total}] ${case_name}"                  | tee -a "${DRIVER_LOG}"
    echo "# 时间: $(date)"                                        | tee -a "${DRIVER_LOG}"
    echo "##########################################################" | tee -a "${DRIVER_LOG}"

    update_progress "当前: [${case_idx}/${total}] ${case_name}  (运行中，开始 $(date '+%F %T'))"

    if [ ! -f "${case_script}" ]; then
        echo " [SKIP] 找不到脚本: ${case_script}" | tee -a "${DRIVER_LOG}"
        SKIP_LIST+=("${case_name}")
        continue
    fi

    if [ ! -x "${case_script}" ]; then
        chmod +x "${case_script}" 2>/dev/null || true
    fi

    # 每个 case 执行前: 切驱动 → LBA Format -l 2 → 切回 uio（DRY-RUN 时跳过，不碰盘）
    if [ "${DRY_RUN}" != "1" ]; then
        prepare_device_format "${DEVICE}" "${DRIVER_LOG}"
        if [ $? -ne 0 ]; then
            echo " [FAIL] ${case_name} (LBA Format 失败, 跳过)" | tee -a "${DRIVER_LOG}"
            FAIL_LIST+=("${case_name} rc=LBA_FORMAT_ERR")
            printf '%s\t%s\t%s\n' "${case_name}" "FAIL" "0" >> "${RESULTS_TSV}"
            continue
        fi
        # 若 config 未固定容量(auto)，用探测值供水位换算
        if [ "${CAPACITY_GB}" = "auto" ] && [ -n "${PREPARED_CAP_GB:-}" ]; then
            export CAPACITY_GB="${PREPARED_CAP_GB}"
        fi
    fi

    case_start=$(date +%s)
    # 记录本 case 在 driver.log 中的起始行号, 便于后续抽取失败组合
    case_start_line=$(wc -l < "${DRIVER_LOG}")
    # 每个 case 归档到独立目录: <run_|quick_|dryrun_run_|dryrun_quick_><ts>/cases/<case_name>/
    # recordstoreperf 固定名称日志写到启动目录；同一盘同一次 run 共享一个独立 workdir/二进制副本。
    export PERF_RESULT_DIR="${RUN_RESULT_DIR}/cases/${case_name}"
    export PERF_WORK_DIR="${RUN_WORK_DIR}"
    bash "${case_script}" "${DEVICE}" 2>&1 | tee -a "${DRIVER_LOG}"
    rc=${PIPESTATUS[0]}
    case_end=$(date +%s)
    elapsed=$((case_end - case_start))

    if [ "${rc}" -eq 0 ]; then
        if [ "${DRY_RUN}" = "1" ]; then
            echo " [DRY] ${case_name} (仅生成命令, 耗时 ${elapsed}s)" | tee -a "${DRIVER_LOG}"
            DRY_LIST+=("${case_name} (${elapsed}s)")
        else
            echo " [FINISHED] ${case_name} (耗时 ${elapsed}s)" | tee -a "${DRIVER_LOG}"
            PASS_LIST+=("${case_name} (${elapsed}s)")
            printf '%s\t%s\t%s\n' "${case_name}" "FINISHED" "${elapsed}" >> "${RESULTS_TSV}"
        fi
    else
        echo " [FAIL] ${case_name} (rc=${rc}, 耗时 ${elapsed}s)" | tee -a "${DRIVER_LOG}"
        printf '%s\t%s\t%s\n' "${case_name}" "FAIL" "${elapsed}" >> "${RESULTS_TSV}"
        FAIL_LIST+=("${case_name} rc=${rc} (${elapsed}s)")
        # 仅在本 case 输出范围内抽取由 _common.sh 打印的 [失败] 组合行
        while IFS= read -r combo_line; do
            FAIL_COMBO_LIST+=("${combo_line# }")
        done < <(tail -n +$((case_start_line + 1)) "${DRIVER_LOG}" | grep '^ \[失败\] ' || true)
    fi
done

update_progress "全部完成: 通过 ${#PASS_LIST[@]} / 失败 ${#FAIL_LIST[@]} / 跳过 ${#SKIP_LIST[@]} (共 ${total})"

# -----------------------------------------------------------------------------
# 汇总
# -----------------------------------------------------------------------------
{
    echo "========================================================"
    echo "单盘性能测试汇总报告"
    echo "设备:       ${DEVICE}"
    echo "时间戳:     ${TIMESTAMP}"
    echo "结果目录:   ${RUN_RESULT_DIR}"
    echo "========================================================"
    echo ""
    echo "[FINISHED] 通过 (${#PASS_LIST[@]}):"
    [ "${#PASS_LIST[@]}" -gt 0 ] && for c in "${PASS_LIST[@]}"; do echo "  - ${c}"; done
    echo ""
    if [ "${DRY_RUN}" = "1" ]; then
        echo "[DRY-RUN] 预演 (${#DRY_LIST[@]}):"
        [ "${#DRY_LIST[@]}" -gt 0 ] && for c in "${DRY_LIST[@]}"; do echo "  - ${c}"; done
        echo ""
    fi
    echo "[FAIL] 失败 (${#FAIL_LIST[@]}):"
    [ "${#FAIL_LIST[@]}" -gt 0 ] && for c in "${FAIL_LIST[@]}"; do echo "  - ${c}"; done
    echo ""
    echo "[FAIL-COMBO] 失败组合明细 (${#FAIL_COMBO_LIST[@]}):"
    [ "${#FAIL_COMBO_LIST[@]}" -gt 0 ] && for c in "${FAIL_COMBO_LIST[@]}"; do echo "  - ${c}"; done
    echo ""
    echo "[SKIP] 跳过 (${#SKIP_LIST[@]}):"
    [ "${#SKIP_LIST[@]}" -gt 0 ] && for c in "${SKIP_LIST[@]}"; do echo "  - ${c}"; done
    echo ""
    echo "========================================================"
    echo "总计:   ${total} 个"
    echo "通过:   ${#PASS_LIST[@]}"
    [ "${DRY_RUN}" = "1" ] && echo "预演:   ${#DRY_LIST[@]}"
    echo "失败:   ${#FAIL_LIST[@]}"
    echo "跳过:   ${#SKIP_LIST[@]}"
    echo "========================================================"
    echo ""
    echo "手动操作提示:"
    echo "  1. Case 22 (Data Retention): Day0完成后需断电静置，Day7-Day14每天上电测试"
    echo "  2. Case 27/28 (CMB SQ): 需提前执行nvme admin-passthru使能CMB并上下电"
    echo "  3. Case 30 (E2E CRC): 需提前执行nvme admin-passthru并format到4096+16 LBA"
    echo ""
    echo "硬盘基础信息:        ${DEVICE_INFO_FILE}"
    echo "CPU/NUMA 信息:       ${CPU_NUMA_INFO_FILE}"
    echo "env_check 巡检快照:  ${ENV_CHECK_FILE}"
    echo "盘顶层最新副本:      ${DISK_DIR}/device_info.txt , ${DISK_DIR}/cpu_numa_info.txt , ${DISK_DIR}/env_check.txt"
    echo "各 case 详细日志:     ${RUN_RESULT_DIR}/cases/<case_name>/"
    echo "recordstoreperf工作目录: ${RUN_WORK_DIR}"
    echo "本次驱动日志:        ${DRIVER_LOG}"
    echo "机器可读结果:        ${RESULTS_TSV}"
    [ "${DRY_RUN}" = "1" ] && echo "dry-run说明:         本目录仅用于预演命令(.cmd)，未执行 case，不代表通过/失败结果"
    echo "最近结果软链:        ${SCRIPT_DIR}/results/${DEVICE}/latest"
    if [ "${#FAIL_LIST[@]}" -gt 0 ]; then
        echo ""
        echo "仅重跑本次失败的 case:  sudo ./run_tests.sh ${DEVICE}$( [ "${QUICK}" = 1 ] && echo ' --quick' ) --rerun-failed"
        echo "跳过已通过续跑剩余:      sudo ./run_tests.sh ${DEVICE}$( [ "${QUICK}" = 1 ] && echo ' --quick' ) --resume"
    fi
} | tee "${SUMMARY_FILE}"

echo ""
echo "=========================================================="
echo " 所有测试执行完成"
echo " 结束时间: $(date)"
echo " 汇总报告: ${SUMMARY_FILE}"
echo "=========================================================="

# 只要有失败 case，整体返回非 0，便于 CI 集成
if [ "${#FAIL_LIST[@]}" -gt 0 ]; then
    exit 1
fi
exit 0
