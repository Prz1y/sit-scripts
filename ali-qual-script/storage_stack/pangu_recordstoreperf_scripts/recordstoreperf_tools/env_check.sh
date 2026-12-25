#!/bin/bash
# =============================================================================
# env_check.sh —— 测试环境检查 / 盘信息巡检工具（只读，不改动任何设备状态）
# -----------------------------------------------------------------------------
# 功能:
#   1) 环境预检: root 权限、依赖命令(nvme/lspci/modprobe/blockdev/taskset/file/readelf)、recordstoreperf 二进制/动态库、
#      uio_pci_generic 驱动、HugePages 状态
#   2) 列出所有 NVMe 盘: 绑定驱动 / 内核设备(Node) / 当前 LBA 格式 / 型号，区分:
#        内核态(nvme) / 用户态(uio_pci_generic) / 未绑定
#   3) 打印 nvme list 原始信息(仅内核态盘)，按 Node 与 BDF 对应
#   4) 容量确认: 实测测试盘容量并与 config/disk.conf 的 CAPACITY_GB 对比、给出建议
#
# 用法:
#   ./env_check.sh              # 全量检查 + 盘清单 + 容量确认(仅提示)
#   ./env_check.sh <bdf>        # 只看某块盘(接受 0000:87:00.0 或 0000:87:00.00)
#   ./env_check.sh --confirm-capacity   # 容量不一致时交互确认并写回 disk.conf 的 CAPACITY_GB
#   sudo ./env_check.sh --install-deps  # 自动安装缺失依赖工具(需可用 yum/dnf/apt/zypper)
#   sudo ./env_check.sh --init-hugepages # 初始化 HugePages(off 按参测盘数全局分配；on 按 node 均分)
#   sudo ./env_check.sh --clean-stale-hugepages # 停止残留测试进程、清理 SPDK 残留文件并释放各 node 空闲大页
#   sudo ./env_check.sh         # 建议加 sudo，否则 nvme/format 等信息可能读不全
# 注意: 用户态(uio_pci_generic)的盘已交给 recordstoreperf 接管，内核无法读取其 id-ns(容量/LBA 格式等)，
#       如需查看其 LBA/容量详情，请先用 disk_bind_one_disk.sh 切回 nvme。
# =============================================================================

# 依赖 bash；被 sh / bash --posix 调起时自动改用 bash 重跑
if [ -z "${BASH_VERSION:-}" ] || shopt -qo posix 2>/dev/null; then
    exec bash "$0" "$@"
fi

set -u

# 兼容通过 `bash -s`/stdin 运行(此时 BASH_SOURCE 为空)，避免 set -u 下未绑定报错
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || pwd)"
[ -f "${SCRIPT_DIR}/lib/perf_lib.sh" ] && source "${SCRIPT_DIR}/lib/perf_lib.sh"
if ! declare -f log_info >/dev/null 2>&1; then
    log_info() { echo "[INFO] $*"; }
    log_ok()   { echo "[ OK ] $*"; }
    log_warn() { echo "[WARN] $*"; }
    log_err()  { echo "[FAIL] $*"; }
fi
WARN_COUNT=0
FAIL_COUNT=0
_base_log_warn=$(declare -f log_warn)
_base_log_err=$(declare -f log_err)
eval "${_base_log_warn/log_warn/__base_log_warn}"
eval "${_base_log_err/log_err/__base_log_err}"
log_warn() { WARN_COUNT=$((WARN_COUNT + 1)); __base_log_warn "$@"; }
log_err()  { FAIL_COUNT=$((FAIL_COUNT + 1)); __base_log_err "$@"; }

ONLY_BDF=""
CONFIRM_CAP=0     # --confirm-capacity: 实测容量与 disk.conf 不一致时交互确认并写回
INSTALL_DEPS=0    # --install-deps: 自动安装缺失依赖工具
INIT_HUGEPAGES=0  # --init-hugepages: 自动初始化大页
CLEAN_STALE_HUGEPAGES=0 # --clean-stale-hugepages: 停止残留测试进程、清理 SPDK 残留文件并释放各 node 空闲大页
while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) sed -n '3,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        --confirm-capacity) CONFIRM_CAP=1 ;;
        --install-deps) INSTALL_DEPS=1 ;;
        --init-hugepages) INIT_HUGEPAGES=1 ;;
        --clean-stale-hugepages|--clean-stale-hugepage) CLEAN_STALE_HUGEPAGES=1 ;;
        -*) log_warn "忽略未知选项: $1" ;;
        *) [ -z "${ONLY_BDF}" ] && ONLY_BDF="$1" ;;
    esac
    shift
done

# 把输入 BDF 归一化为 sysfs 格式(去掉 recordstoreperf 末尾多余的 0)
# 0000:87:00.00 -> 0000:87:00.0 ; 0000:87:00.0 保持不变
normalize_sysfs_bdf() {
    echo "$1" | sed 's/\.\([0-9]\)[0-9]$/.\1/'
}

add_unique_word() {   # <list> <word>
    case " $1 " in
        *" $2 "*) printf '%s' "$1" ;;
        *) printf '%s %s' "$1" "$2" | sed 's/^ *//' ;;
    esac
}

detect_install_cmd() {   # <packages>
    local pkgs="$*"
    if command -v dnf >/dev/null 2>&1; then
        printf 'sudo dnf install -y %s\n' "${pkgs}"
    elif command -v yum >/dev/null 2>&1; then
        printf 'sudo yum install -y %s\n' "${pkgs}"
    elif command -v apt-get >/dev/null 2>&1; then
        printf 'sudo apt-get update && sudo apt-get install -y %s\n' "${pkgs}"
    elif command -v zypper >/dev/null 2>&1; then
        printf 'sudo zypper install -y %s\n' "${pkgs}"
    else
        return 1
    fi
}

install_deps() {   # <packages>
    local pkgs="$*"
    if [ -z "${pkgs}" ]; then
        return 0
    fi
    if [ "$(id -u)" -ne 0 ]; then
        log_err "--install-deps 需要 root，请使用 sudo ./env_check.sh --install-deps"
        return 1
    fi
    if command -v dnf >/dev/null 2>&1; then
        dnf install -y ${pkgs}
    elif command -v yum >/dev/null 2>&1; then
        yum install -y ${pkgs}
    elif command -v apt-get >/dev/null 2>&1; then
        apt-get update && apt-get install -y ${pkgs}
    elif command -v zypper >/dev/null 2>&1; then
        zypper install -y ${pkgs}
    else
        log_err "未找到支持的包管理器(dnf/yum/apt-get/zypper)，请手动安装: ${pkgs}"
        return 1
    fi
}

detect_glibc_install_cmd() {
    if command -v dnf >/dev/null 2>&1; then
        printf 'sudo dnf install -y glibc glibc-common\n'
    elif command -v yum >/dev/null 2>&1; then
        printf 'sudo yum install -y glibc glibc-common\n'
    elif command -v apt-get >/dev/null 2>&1; then
        printf 'sudo apt-get update && sudo apt-get install -y libc6 libc-bin\n'
    elif command -v zypper >/dev/null 2>&1; then
        printf 'sudo zypper install -y glibc\n'
    else
        return 1
    fi
}

version_ge() {   # <have> <need>
    awk -v have="$1" -v need="$2" '
    BEGIN {
        split(have, h, "."); split(need, n, ".");
        for (i = 1; i <= 4; i++) {
            hv = (h[i] == "" ? 0 : h[i] + 0);
            nv = (n[i] == "" ? 0 : n[i] + 0);
            if (hv > nv) exit 0;
            if (hv < nv) exit 1;
        }
        exit 0;
    }'
}

glibc_install_hint() {
    local install_cmd
    if install_cmd=$(detect_glibc_install_cmd); then
        echo "建议先补齐 glibc 运行时/检查工具:"
        echo "  ${install_cmd}"
    else
        echo "建议手动安装 glibc 运行时、file、binutils(readelf) 与 ldd 工具"
    fi
}

config_value() {   # <key>
    local key="$1" conf="${SCRIPT_DIR}/config/disk.conf"
    [ -f "${conf}" ] || return 0
    [[ "${key}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || return 1
    (
        set +u
        # disk.conf 是 bash 配置文件；用 source 读取可正确处理引号与行尾注释。
        # shellcheck disable=SC1090
        . "${conf}" >/dev/null 2>&1 || exit 0
        eval 'printf "%s\n" "${'"${key}"'-}"'
    )
}

configured_parallel_worker_count() {
    local parallel d count=0
    parallel=$(config_value PARALLEL_DISKS)
    for d in ${parallel}; do
        [ -n "${d}" ] && count=$((count + 1))
    done
    printf '%s\n' "${count}"
}

configured_parallel_disk_count() {
    configured_parallel_worker_count
}

configured_hugepage_worker_count() {
    local d count=0
    while IFS= read -r d; do
        [ -n "${d}" ] && count=$((count + 1))
    done <<EOF
$(configured_unique_disks)
EOF
    [ "${count}" -lt 1 ] && count=1
    printf '%s\n' "${count}"
}

configured_max_concurrent_perf_count() {
    configured_hugepage_worker_count
}

configured_concurrent_disk_count() {
    configured_max_concurrent_perf_count
}

configured_disks() {
    local serial parallel d
    serial=$(config_value SERIAL_DISK)
    parallel=$(config_value PARALLEL_DISKS)
    [ -n "${serial}" ] && printf '%s\n' "${serial}"
    for d in ${parallel}; do
        [ -n "${d}" ] && printf '%s\n' "${d}"
    done
}

configured_unique_disks() {
    local d norm seen=""
    while IFS= read -r d; do
        [ -n "${d}" ] || continue
        norm=$(normalize_sysfs_bdf "${d}")
        case " ${seen} " in
            *" ${norm} "*) ;;
            *)
                seen="${seen} ${norm}"
                printf '%s\n' "${d}"
                ;;
        esac
    done <<EOF
$(configured_disks)
EOF
}

hugepage_target_pages() {
    local workers pages pages_per_worker=1024
    workers=$(configured_hugepage_worker_count)
    pages=$((pages_per_worker * workers))
    printf '%s\n' "${pages}"
}

print_hugepage_init_hint() {
    local workers pages="${1:-}"
    workers=$(configured_hugepage_worker_count)
    [ -n "${pages}" ] || pages=$(hugepage_target_pages)
    echo "建议初始化 HugePages(唯一参测盘共${workers}块，每盘1024页/2GB):"
    echo "  注: SERIAL_DISK 可复用到 PARALLEL_DISKS；这里按唯一参测盘数计算。"
    # echo "  sudo mkdir -p /dev/hugepages"
    # echo "  sudo mount -t hugetlbfs nodev /dev/hugepages"
    # echo "  echo ${pages} | sudo tee /sys/kernel/mm/hugepages/hugepages-2048kB/nr_hugepages"
    # echo "  echo never | sudo tee /sys/kernel/mm/transparent_hugepage/enabled"
    # echo "  echo never | sudo tee /sys/kernel/mm/transparent_hugepage/defrag"
}

numa_mode() {
    local mode
    mode=$(config_value NUMA_MODE)
    [ -n "${mode}" ] || mode="off"
    mode=$(printf '%s\n' "${mode}" | tr 'A-Z' 'a-z')
    case "${mode}" in
        on|off) printf '%s\n' "${mode}" ;;
        *) log_warn "未知 NUMA_MODE=${mode}，按 off 处理" >&2; printf '%s\n' "off" ;;
    esac
}

disk_numa_node() {   # <bdf>
    local bdf sysfs_bdf node_file node
    bdf="$1"
    [ -n "${bdf}" ] || return 1
    sysfs_bdf=$(normalize_sysfs_bdf "${bdf}")
    node_file="/sys/bus/pci/devices/${sysfs_bdf}/numa_node"
    [ -r "${node_file}" ] || return 1
    node=$(cat "${node_file}" 2>/dev/null)
    case "${node}" in
        ''|*[!0-9]*|-*) return 1 ;;
        *) printf '%s\n' "${node}" ;;
    esac
}

hex_digit_value() {
    case "$1" in
        0) echo 0 ;; 1) echo 1 ;; 2) echo 2 ;; 3) echo 3 ;;
        4) echo 4 ;; 5) echo 5 ;; 6) echo 6 ;; 7) echo 7 ;;
        8) echo 8 ;; 9) echo 9 ;; a|A) echo 10 ;; b|B) echo 11 ;;
        c|C) echo 12 ;; d|D) echo 13 ;; e|E) echo 14 ;; f|F) echo 15 ;;
        *) return 1 ;;
    esac
}

cpu_mask_to_cpus() {   # <hex-mask>
    local mask val len i ch nibble bit cpu=0
    mask="$1"
    mask="${mask#0x}"; mask="${mask#0X}"; mask="${mask//,/}"
    [ -n "${mask}" ] || return 1
    len=${#mask}
    for ((i=len-1; i>=0; i--)); do
        ch="${mask:i:1}"
        nibble=$(hex_digit_value "${ch}") || return 1
        for bit in 0 1 2 3; do
            if [ $((nibble & (1 << bit))) -ne 0 ]; then
                printf '%s\n' "${cpu}"
            fi
            cpu=$((cpu + 1))
        done
    done
}

cpu_spec_to_cpus() {   # <hex-mask-or-cpu-id>
    local spec="$1"
    case "${spec}" in
        0x*|0X*) cpu_mask_to_cpus "${spec}" ;;
        ''|*[!0-9]*) return 1 ;;
        *) printf '%s\n' "${spec}" ;;
    esac
}

cpu_numa_node() {   # <cpu-id>
    local cpu="$1" p
    for p in /sys/devices/system/cpu/cpu"${cpu}"/node[0-9]*; do
        [ -e "${p}" ] || continue
        basename "${p}" | sed 's/^node//'
        return 0
    done
    return 1
}

cpu_spec_numa_nodes() {   # <hex-mask-or-cpu-id>
    local cpu node nodes=""
    while IFS= read -r cpu; do
        [ -n "${cpu}" ] || continue
        node=$(cpu_numa_node "${cpu}" || true)
        [ -n "${node}" ] || { printf 'UNKNOWN(cpu%s)\n' "${cpu}"; continue; }
        case " ${nodes} " in
            *" ${node} "*) ;;
            *) nodes="${nodes} ${node}"; printf '%s\n' "${node}" ;;
        esac
    done <<EOF
$(cpu_spec_to_cpus "$1" 2>/dev/null)
EOF
}

numa_platform_detected() {
    local count
    count=$(ls -d /sys/devices/system/node/node[0-9]* 2>/dev/null | wc -l | awk '{print $1}')
    [ "${count:-0}" -gt 1 ] 2>/dev/null
}

validate_numa_disk_cpu_config() {
    local mode serial serial_cpu serial_io_cpu parallel parallel_cpus parallel_io_cpus d cpu io_cpu i failed=0 disk_node cpu_list cpu_count cpu_nodes node_count node io_cpu_list io_cpu_count io_cpu_nodes io_node_count io_node
    mode=$(numa_mode)
    section "NUMA 配置检查"
    if [ "${mode}" != "on" ]; then
        if numa_platform_detected; then
            log_warn "检测到 NUMA 平台，但 NUMA_MODE=off；将跳过盘/CPU 同 node 校验，性能对比可能受跨 NUMA 影响"
        else
            log_ok "NUMA_MODE=off，按非 NUMA/全局模式检查"
        fi
        return 0
    fi

    serial=$(config_value SERIAL_DISK)
    serial_cpu=$(config_value SERIAL_CPU)
    serial_io_cpu=$(config_value SERIAL_IO_THREAD_CPU)
    parallel=$(config_value PARALLEL_DISKS)
    parallel_cpus=$(config_value PARALLEL_CPUS)
    parallel_io_cpus=$(config_value PARALLEL_IO_THREAD_CPUS)

    check_pair() {
        local label="$1" disk="$2" cpu_spec="$3" io_cpu_spec="${4:-}"
        [ -n "${disk}" ] || return 0
        if [ -z "${cpu_spec}" ]; then
            log_err "${label}: ${disk} 未配置 CPU"
            failed=1
            return 0
        fi
        disk_node=$(disk_numa_node "${disk}" || true)
        if [ -z "${disk_node}" ]; then
            log_err "${label}: 无法读取 ${disk} 的 numa_node"
            failed=1
            return 0
        fi
        cpu_list=$(cpu_spec_to_cpus "${cpu_spec}" 2>/dev/null | tr '\n' ' ')
        cpu_count=$(printf '%s\n' "${cpu_list}" | awk '{print NF}')
        if [ "${cpu_count:-0}" -eq 0 ] 2>/dev/null; then
            log_err "${label}: CPU ${cpu_spec} 未解析出 CPU id"
            failed=1
            return 0
        fi
        cpu_nodes=$(cpu_spec_numa_nodes "${cpu_spec}" | tr '\n' ' ')
        node_count=$(printf '%s\n' "${cpu_nodes}" | awk '{print NF}')
        if printf '%s\n' "${cpu_nodes}" | grep -q 'UNKNOWN'; then
            log_err "${label}: CPU ${cpu_spec} 中存在无法识别 NUMA node 的 CPU: ${cpu_nodes}"
            failed=1
            return 0
        fi
        if [ "${node_count:-0}" -ne 1 ] 2>/dev/null; then
            log_err "${label}: CPU ${cpu_spec} 跨 NUMA node(${cpu_nodes})，要求每盘 CPU 在同一 node"
            failed=1
            return 0
        fi
        node=$(printf '%s\n' "${cpu_nodes}" | awk '{print $1}')
        if [ "${node}" != "${disk_node}" ]; then
            log_err "${label}: 盘 ${disk} 在 node${disk_node}，CPU ${cpu_spec}(CPU ${cpu_list}) 在 node${node}，不符合预期"
            failed=1
            return 0
        fi
        if [ "${cpu_count:-0}" -ne 1 ] 2>/dev/null; then
            log_warn "${label}: CPU ${cpu_spec} 包含 ${cpu_count} 个 CPU(${cpu_list})；建议每盘绑定 1 个物理核"
        fi
        if [ -n "${io_cpu_spec}" ]; then
            io_cpu_list=$(cpu_spec_to_cpus "${io_cpu_spec}" 2>/dev/null | tr '\n' ' ')
            io_cpu_count=$(printf '%s\n' "${io_cpu_list}" | awk '{print NF}')
            if [ "${io_cpu_count:-0}" -eq 0 ] 2>/dev/null; then
                log_err "${label}: IOThread CPU ${io_cpu_spec} 未解析出 CPU id"
                failed=1
                return 0
            fi
            io_cpu_nodes=$(cpu_spec_numa_nodes "${io_cpu_spec}" | tr '\n' ' ')
            io_node_count=$(printf '%s\n' "${io_cpu_nodes}" | awk '{print NF}')
            if printf '%s\n' "${io_cpu_nodes}" | grep -q 'UNKNOWN'; then
                log_err "${label}: IOThread CPU ${io_cpu_spec} 中存在无法识别 NUMA node 的 CPU: ${io_cpu_nodes}"
                failed=1
                return 0
            fi
            if [ "${io_node_count:-0}" -ne 1 ] 2>/dev/null; then
                log_err "${label}: IOThread CPU ${io_cpu_spec} 跨 NUMA node(${io_cpu_nodes})，要求每盘 IOThread CPU 在同一 node"
                failed=1
                return 0
            fi
            io_node=$(printf '%s\n' "${io_cpu_nodes}" | awk '{print $1}')
            if [ "${io_node}" != "${disk_node}" ]; then
                log_err "${label}: 盘 ${disk} 在 node${disk_node}，IOThread CPU ${io_cpu_spec}(CPU ${io_cpu_list}) 在 node${io_node}，不符合预期"
                failed=1
                return 0
            fi
            if [ "${io_cpu_count:-0}" -ne 1 ] 2>/dev/null; then
                log_warn "${label}: IOThread CPU ${io_cpu_spec} 包含 ${io_cpu_count} 个 CPU(${io_cpu_list})；建议指定 1 个物理核"
            fi
            log_ok "${label}: 盘 ${disk} node${disk_node} / CPU ${cpu_spec}(CPU ${cpu_list}) node${node} / IOThread CPU ${io_cpu_spec}(CPU ${io_cpu_list}) node${io_node}"
        else
            log_ok "${label}: 盘 ${disk} node${disk_node} / CPU ${cpu_spec}(CPU ${cpu_list}) node${node}"
        fi
    }

    check_pair "串行盘" "${serial}" "${serial_cpu}" "${serial_io_cpu}"

    i=0
    for d in ${parallel}; do
        i=$((i + 1))
        cpu=$(printf '%s\n' "${parallel_cpus}" | awk -v idx="${i}" '{print $idx}')
        io_cpu=$(printf '%s\n' "${parallel_io_cpus}" | awk -v idx="${i}" '{print $idx}')
        check_pair "并行盘${i}" "${d}" "${cpu}" "${io_cpu}"
    done

    [ "${failed}" -eq 0 ] || return 1
    return 0
}

numa_hugepage_nr_file() {   # <node>
    printf '/sys/devices/system/node/node%s/hugepages/hugepages-2048kB/nr_hugepages\n' "$1"
}

numa_hugepage_free_file() {   # <node>
    printf '/sys/devices/system/node/node%s/hugepages/hugepages-2048kB/free_hugepages\n' "$1"
}

declare -a PLAN_NODES=()
declare -a PLAN_PAGES=()
declare -a PLAN_DISKS=()
declare -a DISK_NODES=()
declare -a PHASE_NODES=()
declare -a PHASE_DISKS=()

numa_plan_index() {   # <node>
    local node="$1" i
    for ((i=0; i<${#PLAN_NODES[@]}; i++)); do
        [ "${PLAN_NODES[$i]}" = "${node}" ] && { printf '%s\n' "${i}"; return 0; }
    done
    printf '%s\n' "-1"
}

numa_plan_add() {   # <node> <pages> <disk-inc>
    local node="$1" pages="$2" disk_inc="${3:-0}" idx
    idx=$(numa_plan_index "${node}")
    if [ "${idx}" -lt 0 ]; then
        PLAN_NODES+=("${node}")
        PLAN_PAGES+=("${pages}")
        PLAN_DISKS+=("${disk_inc}")
    else
        PLAN_PAGES[$idx]=$(( ${PLAN_PAGES[$idx]} + pages ))
        PLAN_DISKS[$idx]=$(( ${PLAN_DISKS[$idx]} + disk_inc ))
    fi
}

numa_plan_set_max() {   # <node> <pages> <disk-count>
    local node="$1" pages="$2" disk_count="${3:-0}" idx
    idx=$(numa_plan_index "${node}")
    if [ "${idx}" -lt 0 ]; then
        PLAN_NODES+=("${node}")
        PLAN_PAGES+=("${pages}")
        PLAN_DISKS+=("${disk_count}")
    elif [ "${pages}" -gt "${PLAN_PAGES[$idx]}" ] 2>/dev/null; then
        PLAN_PAGES[$idx]="${pages}"
        PLAN_DISKS[$idx]="${disk_count}"
    fi
}

numa_node_list_add_unique() {   # <node>
    local node="$1" n
    for n in "${DISK_NODES[@]}"; do
        [ "${n}" = "${node}" ] && return 0
    done
    DISK_NODES+=("${node}")
}

phase_node_add_disk() {   # <node>
    local node="$1" i
    for ((i=0; i<${#PHASE_NODES[@]}; i++)); do
        if [ "${PHASE_NODES[$i]}" = "${node}" ]; then
            PHASE_DISKS[$i]=$(( ${PHASE_DISKS[$i]} + 1 ))
            return 0
        fi
    done
    PHASE_NODES+=("${node}")
    PHASE_DISKS+=(1)
}

build_numa_hugepage_plan() {
    local mode disk node node_dir idx nr_file pages_per_disk=1024 disk_count=0 node_count=0 total_pages base_pages extra_pages pages
    PLAN_NODES=()
    PLAN_PAGES=()
    PLAN_DISKS=()
    DISK_NODES=()
    PHASE_NODES=()
    PHASE_DISKS=()

    mode=$(numa_mode)
    case "${mode}" in
        off) return 1 ;;
        on) ;;
    esac

    while IFS= read -r disk; do
        [ -n "${disk}" ] || continue
        disk_count=$((disk_count + 1))
    done <<EOF
$(configured_unique_disks)
EOF

    if [ "${disk_count}" -eq 0 ] 2>/dev/null; then
        log_err "NUMA_MODE=on 但 disk.conf 未配置参测盘" >&2
        return 2
    fi

    for node_dir in /sys/devices/system/node/node[0-9]*; do
        [ -d "${node_dir}" ] || continue
        node="${node_dir##*/node}"
        nr_file=$(numa_hugepage_nr_file "${node}")
        [ -e "${nr_file}" ] || continue
        PLAN_NODES+=("${node}")
        PLAN_PAGES+=(0)
        PLAN_DISKS+=(0)
        node_count=$((node_count + 1))
    done

    if [ "${#PLAN_NODES[@]}" -eq 0 ] 2>/dev/null; then
        log_err "NUMA_MODE=on 但找不到任何 node 级 2MB HugePages 配置文件" >&2
        return 2
    fi

    total_pages=$((disk_count * pages_per_disk))
    base_pages=$((total_pages / node_count))
    extra_pages=$((total_pages % node_count))

    for ((idx=0; idx<${#PLAN_NODES[@]}; idx++)); do
        pages="${base_pages}"
        if [ "${idx}" -lt "${extra_pages}" ] 2>/dev/null; then
            pages=$((pages + 1))
        fi
        PLAN_PAGES[$idx]="${pages}"
        PLAN_DISKS[$idx]="${disk_count}"
    done

    for ((idx=0; idx<${#PLAN_NODES[@]}; idx++)); do
        printf '%s\t%s\t%s\n' "${PLAN_NODES[$idx]}" "${PLAN_PAGES[$idx]}" "${PLAN_DISKS[$idx]}"
    done
}

numa_hugepage_plan_total_pages() {   # <plan>
    local plan="$1" node pages workers total=0
    while IFS=$'\t' read -r node pages workers; do
        [ -n "${node}" ] || continue
        total=$((total + pages))
    done <<EOF
${plan}
EOF
    printf '%s\n' "${total}"
}

print_numa_hugepage_init_hint() {   # <plan>
    local plan="$1" node pages workers total
    total=$(numa_hugepage_plan_total_pages "${plan}")
    echo "建议初始化 HugePages(NUMA 按 node 均分，总计 ${total} 页/约 $((total / 512))GB):"
    while IFS=$'\t' read -r node pages workers; do
        [ -n "${node}" ] || continue
        echo "  node${node}: ${pages} 页(约 $((pages / 512))GB)"
    done <<EOF
${plan}
EOF
    echo "  sudo mkdir -p /dev/hugepages"
    echo "  sudo mount -t hugetlbfs nodev /dev/hugepages"
    while IFS=$'\t' read -r node pages workers; do
        [ -n "${node}" ] || continue
        echo "  echo ${pages} | sudo tee /sys/devices/system/node/node${node}/hugepages/hugepages-2048kB/nr_hugepages"
    done <<EOF
${plan}
EOF
    echo "  echo never | sudo tee /sys/kernel/mm/transparent_hugepage/enabled"
    echo "  echo never | sudo tee /sys/kernel/mm/transparent_hugepage/defrag"
}

hugetlbfs_mounted() {
    mount 2>/dev/null | awk '$3 == "/dev/hugepages" && $5 == "hugetlbfs" { found = 1 } END { exit(found ? 0 : 1) }'
}

list_stale_hugepage_files() {
    [ -d /dev/hugepages ] || return 0
    find /dev/hugepages -maxdepth 1 -type f -name 'spdk*map_*' 2>/dev/null | sort
}

hugepage_related_processes() {
    if command -v pgrep >/dev/null 2>&1; then
        pgrep -af 'spdk|recordstoreperf' 2>/dev/null | grep -v 'pgrep -af' || true
    else
        ps -eo pid,args 2>/dev/null | grep -E 'spdk|recordstoreperf' | grep -v grep || true
    fi
}

hugepage_file_users() {   # <hugepage-file>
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

collect_inuse_stale_hugepage_files() {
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

stale_hugepage_user_pids() {
    local maps pid
    for maps in /proc/[0-9]*/maps; do
        [ -r "${maps}" ] || continue
        if awk '
        {
            for (i = 6; i <= NF; i++) {
                if ($i ~ /^\/dev\/hugepages\/spdk.*map_/) {
                    found = 1
                    exit
                }
            }
        }
        END { exit(found ? 0 : 1) }' "${maps}" 2>/dev/null; then
            pid="${maps#/proc/}"
            pid="${pid%%/*}"
            printf '%s\n' "${pid}"
        fi
    done | sort -n -u
}

recordstoreperf_process_pids() {
    ps -eo pid=,args= 2>/dev/null \
        | awk '$0 ~ /(^|[[:space:]])sudo[[:space:]].*\/recordstoreperf([[:space:]]|$)/ || $0 ~ /(^|[[:space:]])\/[^[:space:]]*recordstoreperf([[:space:]]|$)/ { print $1 }' \
        | awk '$1 ~ /^[0-9]+$/ && $1 > 1' \
        | sort -n -u
}

recordstoreperf_driver_process_pids() {
    ps -eo pid=,args= 2>/dev/null \
        | awk '$0 ~ /(^|[[:space:]])(bash|sh|\/bin\/bash|\/bin\/sh)[[:space:]].*(\/|\.\/)(run_orchestrate|run_tests|run_quick_tests|run_parallel_tests)\.sh([[:space:]]|$)/ { print $1 }' \
        | awk '$1 ~ /^[0-9]+$/ && $1 > 1' \
        | sort -n -u
}

process_cmdline() {   # <pid>
    local pid="$1" cmd
    cmd=$(tr '\0' ' ' < "/proc/${pid}/cmdline" 2>/dev/null)
    [ -n "${cmd}" ] || cmd=$(ps -p "${pid}" -o comm= 2>/dev/null || true)
    printf '%s\n' "${cmd:-<unknown>}"
}

stop_residual_hugepage_processes() {
    local pids pid still_alive=""
    pids=$(
        {
            stale_hugepage_user_pids
            recordstoreperf_process_pids
            recordstoreperf_driver_process_pids
        } | sort -n -u
    )
    [ -n "${pids}" ] || return 0

    log_warn "发现可能残留的测试进程，将先停止再清理:"
    while IFS= read -r pid; do
        [ -n "${pid}" ] || continue
        [ "${pid}" = "$$" ] && continue
        if kill -0 "${pid}" >/dev/null 2>&1; then
            echo "  PID ${pid}: $(process_cmdline "${pid}")"
        fi
    done <<EOF
${pids}
EOF

    while IFS= read -r pid; do
        [ -n "${pid}" ] || continue
        [ "${pid}" = "$$" ] && continue
        kill -0 "${pid}" >/dev/null 2>&1 && kill "${pid}" 2>/dev/null || true
    done <<EOF
${pids}
EOF

    sleep 2

    while IFS= read -r pid; do
        [ -n "${pid}" ] || continue
        [ "${pid}" = "$$" ] && continue
        if kill -0 "${pid}" >/dev/null 2>&1; then
            still_alive="${still_alive} ${pid}"
        fi
    done <<EOF
${pids}
EOF

    if [ -n "${still_alive}" ]; then
        log_warn "以下残留进程未响应 TERM，继续 KILL:${still_alive}"
        for pid in ${still_alive}; do
            kill -9 "${pid}" 2>/dev/null || true
        done
        sleep 1
    fi
}

list_unused_stale_hugepage_files() {
    local f inuse
    inuse=$(collect_inuse_stale_hugepage_files)
    while IFS= read -r f; do
        [ -n "${f}" ] || continue
        if ! printf '%s\n' "${inuse}" | grep -Fx -- "${f}" >/dev/null 2>&1; then
            printf '%s\n' "${f}"
        fi
    done <<EOF
$(list_stale_hugepage_files)
EOF
}

list_inuse_stale_hugepage_files() {
    local f inuse
    inuse=$(collect_inuse_stale_hugepage_files)
    while IFS= read -r f; do
        [ -n "${f}" ] || continue
        if printf '%s\n' "${inuse}" | grep -Fx -- "${f}" >/dev/null 2>&1; then
            printf '%s\n' "${f}"
        fi
    done <<EOF
$(list_stale_hugepage_files)
EOF
}

hugepage_size_mb() {
    awk '/Hugepagesize/{printf "%d", int(($2 + 1023) / 1024)}' /proc/meminfo 2>/dev/null
}

print_stale_hugepage_hint() {
    local files unused inuse count unused_count inuse_count page_mb size_mb sample procs
    files=$(list_stale_hugepage_files)
    [ -n "${files}" ] || return 0
    unused=$(list_unused_stale_hugepage_files)
    inuse=$(list_inuse_stale_hugepage_files)

    count=$(printf '%s\n' "${files}" | grep -c .)
    unused_count=$(printf '%s\n' "${unused}" | grep -c .)
    inuse_count=$(printf '%s\n' "${inuse}" | grep -c .)
    page_mb=$(hugepage_size_mb)
    [ -n "${page_mb}" ] || page_mb=2
    size_mb=$((count * page_mb))
    sample=$(printf '%s\n' "${files}" | head -1)

    log_warn "检测到疑似 SPDK 崩溃残留 hugepage 文件: ${count} 个，约 ${size_mb}MB"
    echo "  示例: ${sample}"
    echo "  未被进程映射(可清理): ${unused_count} 个；仍在使用(会跳过): ${inuse_count} 个"
    procs=$(hugepage_related_processes)
    if [ -n "${procs}" ]; then
        echo "  当前仍发现 SPDK/recordstoreperf 相关进程:"
        printf '%s\n' "${procs}" | sed 's/^/    /'
        echo "  清理命令会先停止残留测试进程，再清理 stale hugepage 文件并释放空闲大页。"
    else
        echo "  未发现 SPDK/recordstoreperf 进程，基本可判断为残留。"
    fi
    [ "${unused_count}" -gt 0 ] 2>/dev/null && echo "  清理命令: sudo ./env_check.sh --clean-stale-hugepages"
}

release_free_hugepages_global() {
    local nr_file="/sys/kernel/mm/hugepages/hugepages-2048kB/nr_hugepages"
    local free_file="/sys/kernel/mm/hugepages/hugepages-2048kB/free_hugepages"
    local current_total current_free current_used final_total final_free

    [ -e "${nr_file}" ] || return 0
    current_total=$(cat "${nr_file}" 2>/dev/null)
    current_free=$(cat "${free_file}" 2>/dev/null)
    current_used=$(( ${current_total:-0} - ${current_free:-0} ))
    [ "${current_used}" -lt 0 ] 2>/dev/null && current_used=0

    if [ "${current_free:-0}" -eq 0 ] 2>/dev/null; then
        echo "  全局: 总数 ${current_total:-0} / 空闲 0，无需释放"
        return 0
    fi

    echo "  全局: 当前总数 ${current_total:-0} / 空闲 ${current_free:-0} / 已用 ${current_used}，设置总数 ${current_used}"
    echo "${current_used}" > "${nr_file}" || { log_err "写入 ${nr_file} 失败"; return 1; }
    final_total=$(cat "${nr_file}" 2>/dev/null)
    final_free=$(cat "${free_file}" 2>/dev/null)
    echo "  全局: 释放后总数 ${final_total:-0} / 空闲 ${final_free:-0}"
}

release_free_hugepages_by_node() {
    local found=0 failed=0 d node nr_file free_file current_total current_free current_used final_total final_free

    for d in /sys/devices/system/node/node[0-9]*; do
        [ -d "${d}" ] || continue
        node="${d##*/node}"
        nr_file="${d}/hugepages/hugepages-2048kB/nr_hugepages"
        free_file="${d}/hugepages/hugepages-2048kB/free_hugepages"
        [ -e "${nr_file}" ] || continue
        found=1
        current_total=$(cat "${nr_file}" 2>/dev/null)
        current_free=$(cat "${free_file}" 2>/dev/null)
        current_used=$(( ${current_total:-0} - ${current_free:-0} ))
        [ "${current_used}" -lt 0 ] 2>/dev/null && current_used=0

        if [ "${current_free:-0}" -eq 0 ] 2>/dev/null; then
            echo "  node${node}: 总数 ${current_total:-0} / 空闲 0，无需释放"
            continue
        fi

        echo "  node${node}: 当前总数 ${current_total:-0} / 空闲 ${current_free:-0} / 已用 ${current_used}，设置总数 ${current_used}"
        if echo "${current_used}" > "${nr_file}"; then
            final_total=$(cat "${nr_file}" 2>/dev/null)
            final_free=$(cat "${free_file}" 2>/dev/null)
            echo "  node${node}: 释放后总数 ${final_total:-0} / 空闲 ${final_free:-0}"
        else
            log_err "写入 ${nr_file} 失败"
            failed=1
        fi
    done

    if [ "${found}" -eq 0 ]; then
        release_free_hugepages_global || failed=1
    fi
    [ "${failed}" -eq 0 ]
}

release_free_hugepages_after_clean() {
    echo
    echo "释放空闲 HugePages(按已用页数保留，避免释放仍在使用的大页):"
    release_free_hugepages_by_node
}

run_clean_stale_hugepages_only() {
    local files unused inuse count unused_count inuse_count page_mb size_mb f users shown

    section "清理 SPDK 残留 HugePages"
    if [ "$(id -u)" -ne 0 ]; then
        log_err "--clean-stale-hugepages 需要 root，请使用 sudo ./env_check.sh --clean-stale-hugepages"
        exit 1
    fi

    stop_residual_hugepage_processes

    files=$(list_stale_hugepage_files)
    if [ -z "${files}" ]; then
        log_ok "未发现 /dev/hugepages/spdk*map_* 残留文件"
        release_free_hugepages_after_clean || exit 1
        log_info "请继续执行环境检查: sudo ./env_check.sh"
        exit 0
    fi

    count=$(printf '%s\n' "${files}" | grep -c .)
    unused=$(list_unused_stale_hugepage_files)
    inuse=$(list_inuse_stale_hugepage_files)
    unused_count=$(printf '%s\n' "${unused}" | grep -c .)
    inuse_count=$(printf '%s\n' "${inuse}" | grep -c .)
    page_mb=$(hugepage_size_mb)
    [ -n "${page_mb}" ] || page_mb=2
    size_mb=$((unused_count * page_mb))

    echo "发现疑似残留 hugepage 文件: ${count} 个"
    echo "  可清理(未被进程映射): ${unused_count} 个，约 ${size_mb}MB"
    echo "  跳过(仍被进程使用):   ${inuse_count} 个"
    echo

    if [ "${inuse_count}" -gt 0 ] 2>/dev/null; then
        echo "以下 hugepage 文件仍在使用，本次不会删除(最多展示20个):"
        shown=0
        while IFS= read -r f; do
            [ -n "${f}" ] || continue
            shown=$((shown + 1))
            [ "${shown}" -gt 20 ] && break
            echo "  ${f}"
            users=$(hugepage_file_users "${f}")
            [ -n "${users}" ] && printf '%s\n' "${users}" | sed 's/^/    PID /'
        done <<EOF
${inuse}
EOF
        [ "${inuse_count}" -gt 20 ] 2>/dev/null && echo "  ... 其余 $((inuse_count - 20)) 个仍在使用文件省略"
        echo
    fi

    if [ "${unused_count}" -eq 0 ] 2>/dev/null; then
        log_warn "没有可清理的未使用 hugepage 残留文件"
        release_free_hugepages_after_clean || exit 1
        log_info "请继续执行环境检查: sudo ./env_check.sh"
        exit 0
    fi

    echo "将删除以下未被进程使用的 hugepage 残留文件:"
    printf '%s\n' "${unused}" | sed 's/^/  /'
    echo

    while IFS= read -r f; do
        [ -n "${f}" ] && rm -f "${f}"
    done <<EOF
${unused}
EOF

    log_ok "未使用的残留 hugepage 文件清理完成"
    release_free_hugepages_after_clean || exit 1
    log_info "请继续执行环境检查: sudo ./env_check.sh"
    exit 0
}

prepare_hugepage_mount_and_thp() {
    local thp
    mkdir -p /dev/hugepages || { log_err "创建 /dev/hugepages 失败"; return 1; }

    if hugetlbfs_mounted; then
        log_ok "hugetlbfs 已挂载"
    else
        mount -t hugetlbfs nodev /dev/hugepages || { log_err "挂载 hugetlbfs 失败"; return 1; }
        log_ok "hugetlbfs 已挂载"
    fi

    for thp in /sys/kernel/mm/transparent_hugepage/enabled /sys/kernel/mm/transparent_hugepage/defrag; do
        if [ -w "${thp}" ]; then
            echo never > "${thp}" || log_warn "写入 ${thp}=never 失败"
        elif [ -e "${thp}" ]; then
            log_warn "${thp} 不可写，跳过关闭 THP"
        fi
    done
}

init_hugepages_global() {
    local pages="$1" nr_file="/sys/kernel/mm/hugepages/hugepages-2048kB/nr_hugepages"

    if [ ! -e "${nr_file}" ]; then
        log_err "找不到 ${nr_file}，当前内核可能未启用 2MB HugePages"
        return 1
    fi

    log_info "开始初始化 HugePages(全局): ${pages} 页(2MB/页，约 $((pages / 512))GB)"
    prepare_hugepage_mount_and_thp || return 1
    echo "${pages}" > "${nr_file}" || { log_err "写入 ${nr_file} 失败"; return 1; }
    log_ok "HugePages 全局总数已设置为 ${pages} 页"
}

init_hugepages_numa() {   # <plan>
    local plan="$1" node target_free worker_count nr_file free_file current_total current_free current_used desired_total

    [ -n "${plan}" ] || return 1
    log_info "开始初始化 HugePages(NUMA node):"
    prepare_hugepage_mount_and_thp || return 1

    while IFS=$'\t' read -r node target_free worker_count; do
        [ -n "${node}" ] || continue
        nr_file=$(numa_hugepage_nr_file "${node}")
        free_file=$(numa_hugepage_free_file "${node}")
        if [ ! -e "${nr_file}" ]; then
            log_err "找不到 ${nr_file}，无法配置 node${node} HugePages"
            return 1
        fi
        current_total=$(cat "${nr_file}" 2>/dev/null)
        current_free=$(cat "${free_file}" 2>/dev/null)
        current_used=$(( ${current_total:-0} - ${current_free:-0} ))
        [ "${current_used}" -lt 0 ] 2>/dev/null && current_used=0
        desired_total=$((current_used + target_free))
        echo "  node${node}: 均分目标空闲 ${target_free} 页(唯一参测盘共 ${worker_count} 块)，当前总数 ${current_total:-0} / 空闲 ${current_free:-0} / 已用 ${current_used}，设置总数 ${desired_total}"
        echo "${desired_total}" > "${nr_file}" || { log_err "写入 ${nr_file} 失败"; return 1; }
    done <<EOF
${plan}
EOF

    log_ok "HugePages NUMA node 配置完成"
}

run_init_hugepages_only() {
    local target current_total current_free current_used desired_total final_total final_free mode plan node pages workers nr_file free_file

    section "HugePages 初始化"
    if [ "$(id -u)" -ne 0 ]; then
        log_err "--init-hugepages 需要 root，请使用 sudo ./env_check.sh --init-hugepages"
        exit 1
    fi

    mode=$(numa_mode)
    if [ "${mode}" = "on" ]; then
        plan=$(build_numa_hugepage_plan) || exit 1
        echo "NUMA_MODE=on，HugePages 按 NUMA node 均分。"
        echo "分配规则: 总目标空闲页数 = 唯一参测盘数 * 1024 页/2GB，然后平均分配到各个 NUMA node。"
        echo "说明: SERIAL_DISK 可复用到 PARALLEL_DISKS；这里按唯一参测盘数计算；不能整除时前几个 node 多 1 页。"
        echo
        print_numa_hugepage_init_hint "${plan}"
        echo
        init_hugepages_numa "${plan}" || exit 1
        echo
        echo "HugePages NUMA 分配结果:"
        while IFS=$'\t' read -r node pages workers; do
            [ -n "${node}" ] || continue
            nr_file=$(numa_hugepage_nr_file "${node}")
            free_file=$(numa_hugepage_free_file "${node}")
            echo "  node${node}: 总数 $(cat "${nr_file}" 2>/dev/null || echo 0) / 空闲 $(cat "${free_file}" 2>/dev/null || echo 0) / 目标空闲 ${pages}"
        done <<EOF
${plan}
EOF
    else
        target=$(hugepage_target_pages)
        current_total=$(awk '/HugePages_Total/{print $2}' /proc/meminfo 2>/dev/null)
        current_free=$(awk '/HugePages_Free/{print $2}' /proc/meminfo 2>/dev/null)
        current_used=$(( ${current_total:-0} - ${current_free:-0} ))
        [ "${current_used}" -lt 0 ] 2>/dev/null && current_used=0
        desired_total=$((current_used + target))

        echo "全局目标空闲页数: ${target} 页(约 $((target / 512))GB)"
        echo "当前 HugePages: 总数 ${current_total:-0} / 空闲 ${current_free:-0} / 已用 ${current_used}"
        echo "本次设置全局总页数: ${desired_total} 页(已用 + 目标空闲)"
        echo
        print_hugepage_init_hint "${desired_total}"
        echo
        echo "NUMA_MODE=off，使用全局 HugePages 配置。"
        init_hugepages_global "${desired_total}" || exit 1

        final_total=$(awk '/HugePages_Total/{print $2}' /proc/meminfo 2>/dev/null)
        final_free=$(awk '/HugePages_Free/{print $2}' /proc/meminfo 2>/dev/null)
        echo
        log_ok "HugePages 初始化完成: 总数 ${final_total:-0} / 空闲 ${final_free:-0}"
    fi
    [ "${mode}" = "on" ] && log_ok "HugePages 初始化完成(NUMA node 分配)"
    log_info "请继续执行环境检查: sudo ./env_check.sh"
    exit 0
}

check_recordstoreperf_runtime_deps() {
    local bin="$1" ldd_out file_out interp needed glibc_need glibc_have
    local detail="" warn_msg=""
    print_dep_detail() {
        echo "recordstoreperf 二进制依赖明细:"
        printf '%s' "${detail}"
    }

    echo "recordstoreperf 二进制信息:"

    if command -v file >/dev/null 2>&1; then
        file_out=$(file "${bin}" 2>/dev/null || true)
        detail="${detail}  file: ${file_out}"$'\n'
        if ! printf '%s\n' "${file_out}" | grep -q 'ELF 64-bit'; then
            log_warn "recordstoreperf 不是 ELF 64-bit，可能不是当前 Linux x86_64 环境可执行文件"
        fi
        if ! printf '%s\n' "${file_out}" | grep -qi 'x86-64'; then
            log_warn "recordstoreperf 不是 x86-64 架构，可能无法在当前环境运行"
        fi
        if ! printf '%s\n' "${file_out}" | grep -qi 'dynamically linked'; then
            log_warn "recordstoreperf 不是动态链接二进制，后续动态库检查可能不适用"
        fi
    else
        log_warn "缺少 file，跳过 ELF 类型/架构检查"
    fi

    if command -v readelf >/dev/null 2>&1; then
        interp=$(readelf -l "${bin}" 2>/dev/null | sed -n 's/.*Requesting program interpreter: \(.*\)]/\1/p' | head -1)
        if [ -n "${interp}" ]; then
            detail="${detail}  interpreter: ${interp}"$'\n'
            if [ -e "${interp}" ]; then
                log_ok "动态链接器存在: ${interp}"
            else
                print_dep_detail
                log_err "动态链接器不存在: ${interp}"
                glibc_install_hint
                return 1
            fi
        else
            log_warn "未从 readelf -l 解析到 program interpreter"
        fi

        needed=$(readelf -d "${bin}" 2>/dev/null | sed -n 's/.*Shared library: \[\(.*\)\]/\1/p')
        if [ -n "${needed}" ]; then
            detail="${detail}  NEEDED:"$'\n'
            detail="${detail}$(printf '%s\n' "${needed}" | sed 's/^/    /')"$'\n'
        else
            log_warn "未从 readelf -d 解析到 NEEDED 依赖"
        fi

        glibc_need=$(readelf -V "${bin}" 2>/dev/null | grep -o 'GLIBC_[0-9.]*' | sed 's/^GLIBC_//' | awk '
        function cmp(a, b,   aa, bb, i, av, bv) {
            split(a, aa, "."); split(b, bb, ".");
            for (i = 1; i <= 4; i++) {
                av = (aa[i] == "" ? 0 : aa[i] + 0);
                bv = (bb[i] == "" ? 0 : bb[i] + 0);
                if (av > bv) return 1;
                if (av < bv) return -1;
            }
            return 0;
        }
        max == "" || cmp($0, max) > 0 { max = $0 }
        END { if (max != "") print max }')
        if [ -n "${glibc_need}" ]; then
            detail="${detail}  需要的最高 GLIBC 符号版本: GLIBC_${glibc_need}"$'\n'
            echo "  需要的最高 GLIBC 符号版本: GLIBC_${glibc_need}"
        else
            log_warn "未从 readelf -V 解析到 GLIBC 符号版本"
        fi
    else
        log_warn "缺少 readelf，跳过 interpreter/NEEDED/GLIBC 符号版本检查"
    fi

    if command -v getconf >/dev/null 2>&1; then
        glibc_have=$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{print $2}' || true)
    fi
    if [ -z "${glibc_have:-}" ] && command -v ldd >/dev/null 2>&1; then
        glibc_have=$(ldd --version 2>/dev/null | sed -n '1s/.* \([0-9][0-9]*\.[0-9][0-9.]*\).*/\1/p')
    fi
    if [ -n "${glibc_have:-}" ]; then
        detail="${detail}  当前系统 glibc 版本: ${glibc_have}"$'\n'
        echo "  当前系统 glibc 版本: ${glibc_have}"
        if [ -n "${glibc_need:-}" ]; then
            if version_ge "${glibc_have}" "${glibc_need}"; then
                log_ok "glibc 版本满足: 当前 ${glibc_have} >= 需要 ${glibc_need}"
            else
                print_dep_detail
                log_err "glibc 版本过低: 当前 ${glibc_have} < 需要 ${glibc_need}"
                glibc_install_hint
                return 1
            fi
        fi
    else
        log_warn "无法识别系统 glibc 版本；Alpine/musl 或极简环境通常不能直接运行该 glibc 二进制"
    fi

    if ! command -v ldd >/dev/null 2>&1; then
        log_warn "缺少 ldd，无法检查动态库实际解析路径"
        glibc_install_hint
        return 0
    fi

    ldd_out=$(ldd "${bin}" 2>&1)
    detail="${detail}recordstoreperf 动态库实际解析(ldd):"$'\n'
    detail="${detail}$(printf '%s\n' "${ldd_out}" | sed 's/^/  /')"$'\n'

    if printf '%s\n' "${ldd_out}" | grep -qi 'not found'; then
        print_dep_detail
        log_err "recordstoreperf 存在缺失动态库，当前环境无法运行该二进制"
        glibc_install_hint
        return 1
    fi

    if printf '%s\n' "${ldd_out}" | grep -qi 'not a dynamic executable'; then
        print_dep_detail
        log_warn "ldd 显示 recordstoreperf 不是动态链接 ELF，跳过动态库解析检查"
        return 0
    fi

    if printf '%s\n' "${ldd_out}" | grep -qi 'not a valid dynamic program'; then
        print_dep_detail
        log_err "ldd 无法识别 recordstoreperf，可能架构/格式不匹配"
        return 1
    fi

    log_ok "recordstoreperf 动态库依赖已满足"
    return 0
}

# =============================================================================
# 一、环境预检
# =============================================================================
section() { echo; echo "=========================================================="; echo " $*"; echo "=========================================================="; }

if [ "${CLEAN_STALE_HUGEPAGES}" = "1" ]; then
    run_clean_stale_hugepages_only
fi

if [ "${INIT_HUGEPAGES}" = "1" ]; then
    run_init_hugepages_only
fi

section "一、环境预检"

# root
if [ "$(id -u)" -eq 0 ]; then
    log_ok "以 root 运行"
else
    log_warn "非 root：nvme id-ns 等可能读取不全，建议 sudo 运行"
fi

# 依赖命令 / 安装建议
# 格式: 命令|包名|用途
REQUIRED_TOOLS="
nvme|nvme-cli|nvme list/id-ns/format/smart-log
lspci|pciutils|枚举 PCI/NVMe 控制器与查询 BDF
modprobe|kmod|加载 nvme/uio_pci_generic 内核模块
modinfo|kmod|检查内核模块是否可用
blockdev|util-linux|读取块设备容量
mount|util-linux|检查/挂载 hugetlbfs
lscpu|util-linux|采集 CPU 拓扑与 NUMA 信息
file|file|检查 recordstoreperf ELF 类型/架构
readelf|binutils|检查 recordstoreperf interpreter/NEEDED/GLIBC 版本
"
missing_cmds=""
missing_pkgs=""
echo "依赖工具:"
while IFS='|' read -r cmd pkg desc; do
    [ -n "${cmd}" ] || continue
    if command -v "${cmd}" >/dev/null 2>&1; then
        log_ok "命令可用: ${cmd} (${desc})"
    else
        log_warn "缺少命令: ${cmd}，建议安装包: ${pkg} (${desc})"
        missing_cmds=$(add_unique_word "${missing_cmds}" "${cmd}")
        missing_pkgs=$(add_unique_word "${missing_pkgs}" "${pkg}")
    fi
done <<EOF
${REQUIRED_TOOLS}
EOF

if [ -n "${missing_pkgs}" ]; then
    echo
    log_warn "缺失依赖命令: ${missing_cmds}"
    if install_cmd=$(detect_install_cmd ${missing_pkgs}); then
        echo
        echo "建议安装命令:"
        echo "  ${install_cmd}"
    else
        echo "建议手动安装这些包: ${missing_pkgs}"
    fi
    if [ "${INSTALL_DEPS}" = "1" ]; then
        echo
        log_info "开始安装缺失依赖包: ${missing_pkgs}"
        install_deps ${missing_pkgs} || exit 1
        echo
        log_info "安装完成，重新检查依赖命令..."
        missing_after=""
        for c in ${missing_cmds}; do
            command -v "${c}" >/dev/null 2>&1 || missing_after=$(add_unique_word "${missing_after}" "${c}")
        done
        if [ -n "${missing_after}" ]; then
            log_err "安装后仍缺少命令: ${missing_after}"
            exit 1
        fi
        log_ok "缺失依赖已安装完成"
    else
        log_info "如需自动安装，运行: sudo ./env_check.sh --install-deps"
    fi
fi

# recordstoreperf 二进制
if [ -x "${SCRIPT_DIR}/recordstoreperf" ]; then
    log_ok "recordstoreperf 存在且可执行: ${SCRIPT_DIR}/recordstoreperf"
    check_recordstoreperf_runtime_deps "${SCRIPT_DIR}/recordstoreperf" || exit 1
else
    log_warn "未找到可执行的 recordstoreperf（应放在仓库根并 chmod +x）"
fi

if [ -f "${SCRIPT_DIR}/config/log.conf" ]; then
    log_ok "recordstoreperf 日志配置存在: ${SCRIPT_DIR}/config/log.conf"
else
    log_warn "未找到 recordstoreperf 日志配置: ${SCRIPT_DIR}/config/log.conf（运行时需复制为 workdir/apsara_log_conf.json）"
fi

# 用户态驱动模块可用性
for m in uio_pci_generic; do
    if [ -d "/sys/bus/pci/drivers/${m}" ] || modinfo "$m" >/dev/null 2>&1; then
        log_ok "用户态驱动可用: ${m}"
    else
        log_warn "用户态驱动不可用: ${m}"
    fi
done

# HugePages
if [ -f /proc/meminfo ]; then
    hp_mode=$(numa_mode)
    hp_size=$(awk '/Hugepagesize/{print $2, $3}' /proc/meminfo 2>/dev/null)
    if [ "${hp_mode}" = "on" ]; then
        hp_plan=$(build_numa_hugepage_plan) || hp_plan=""
        if [ -n "${hp_plan}" ]; then
            hp_total_need=$(numa_hugepage_plan_total_pages "${hp_plan}")
            hp_numa_ok=1
            hp_numa_details=""
            while IFS=$'\t' read -r hp_node hp_target hp_workers; do
                [ -n "${hp_node}" ] || continue
                hp_nr_file=$(numa_hugepage_nr_file "${hp_node}")
                hp_free_file=$(numa_hugepage_free_file "${hp_node}")
                hp_total=$(cat "${hp_nr_file}" 2>/dev/null || echo 0)
                hp_free=$(cat "${hp_free_file}" 2>/dev/null || echo 0)
                hp_used=$(( ${hp_total:-0} - ${hp_free:-0} ))
                [ "${hp_used}" -lt 0 ] 2>/dev/null && hp_used=0
                hp_numa_details="${hp_numa_details}  node${hp_node}: 总数 ${hp_total:-0} / 空闲 ${hp_free:-0} / 已用 ${hp_used} / 目标空闲 ${hp_target} (${hp_workers}盘)\n"
                if [ "${hp_free:-0}" -lt "${hp_target}" ] 2>/dev/null; then
                    hp_numa_ok=0
                fi
            done <<EOF
${hp_plan}
EOF
            if [ "${hp_numa_ok}" = "1" ]; then
                log_ok "HugePages NUMA 分配满足: 目标总空闲 ${hp_total_need} 页(每页 ${hp_size})"
            else
                log_warn "HugePages NUMA 空闲不足: 需要按 NUMA node 均分，目标总空闲 ${hp_total_need} 页(每页 ${hp_size})"
                printf '%b' "${hp_numa_details}"
                echo
                echo "可先停止占用大页的进程释放 HugePages；或运行: sudo ./env_check.sh --init-hugepages"
                print_stale_hugepage_hint
                print_numa_hugepage_init_hint "${hp_plan}"
            fi
        else
            log_warn "HugePages NUMA 计划生成失败，请修正 disk.conf 或改 NUMA_MODE=off"
        fi
    else
        hp_workers=$(configured_max_concurrent_perf_count)
        hp_target=$(hugepage_target_pages)
        hp_total=$(awk '/HugePages_Total/{print $2}' /proc/meminfo 2>/dev/null)
        hp_free=$(awk '/HugePages_Free/{print $2}' /proc/meminfo 2>/dev/null)
        hp_used=$(( ${hp_total:-0} - ${hp_free:-0} ))
        [ "${hp_used}" -lt 0 ] 2>/dev/null && hp_used=0
        hp_desired_total=$((hp_used + hp_target))

        if [ "${hp_free:-0}" -ge "${hp_target}" ] 2>/dev/null; then
            log_ok "HugePages: 总数 ${hp_total} / 空闲 ${hp_free} (每页 ${hp_size})"
        elif [ "${hp_total:-0}" -gt 0 ] 2>/dev/null; then
            log_warn "HugePages 空闲不足: 总数 ${hp_total} / 空闲 ${hp_free} / 已用 ${hp_used}，目标空闲 ${hp_target} 页(唯一参测盘共 ${hp_workers} 块)"
            echo
            echo "可先停止占用大页的进程释放 HugePages；或运行: sudo ./env_check.sh --init-hugepages"
            print_stale_hugepage_hint
            print_hugepage_init_hint "${hp_desired_total}"
        else
            log_warn "HugePages 未分配 (总数 0)，测试前需初始化大页"
            echo
            print_hugepage_init_hint
        fi
    fi
    if hugetlbfs_mounted; then
        log_ok "hugetlbfs 已挂载"
    else
        log_warn "hugetlbfs 未挂载"
        if [ "${hp_total:-0}" -gt 0 ] 2>/dev/null; then
            echo "建议挂载命令:"
            echo "  sudo mkdir -p /dev/hugepages"
            echo "  sudo mount -t hugetlbfs nodev /dev/hugepages"
        fi
    fi
fi

validate_numa_disk_cpu_config

# =============================================================================
# 二、NVMe 盘清单（驱动/节点/当前格式）+ nvme list 原始信息
# =============================================================================
section "二、NVMe 盘清单（驱动绑定态）"

if ! command -v lspci >/dev/null 2>&1; then
    log_err "无 lspci，无法枚举 NVMe 设备"
    exit 1
fi

# 枚举所有 NVMe 控制器 (PCI class 0108 = Non-Volatile memory controller)
declare -a NVME_BDFS=()
while IFS= read -r _b; do
    [ -n "${_b}" ] && NVME_BDFS+=("${_b}")
done < <(lspci -D -d ::0108 2>/dev/null | awk '{print $1}')
if [ "${#NVME_BDFS[@]}" -eq 0 ]; then
    log_warn "未发现 NVMe 控制器 (lspci -d ::0108 为空)"
    exit 0
fi

# 若指定了单盘，过滤
if [ -n "${ONLY_BDF}" ]; then
    want=$(normalize_sysfs_bdf "${ONLY_BDF}")
    NVME_BDFS=("${want}")
fi

kernel_cnt=0; user_cnt=0; unbound_cnt=0
declare -a KCAPS=()   # 内核态盘实测容量(十进制GB)，用于“容量确认”

# current_lba_fmt <ns> -> 输出 "ms 数据字节"（当前生效格式的元数据字节 与 数据块字节）；取不到则空
# 兼容不同 nvme-cli 版本：定位当前 lbaf 时先用 flbas 低4位，失败再回退到带 (in use) 的行
current_lba_fmt() {
    local ns="$1" idns cur line ms lbads
    idns=$(nvme id-ns "${ns}" 2>/dev/null)
    [ -n "${idns}" ] || return 0
    # 途径1: flbas 低4位 -> 对应 lbaf 行
    cur=$(printf '%s\n' "${idns}" | sed -n 's/.*flbas[[:space:]]*:[[:space:]]*\([^[:space:]][^[:space:]]*\).*/\1/p' | head -1)
    if [ -n "${cur}" ]; then
        cur=$(( cur & 0xF ))
        line=$(printf '%s\n' "${idns}" | grep -iE "lbaf[[:space:]]+${cur}[[:space:]]*:" | head -1)
    fi
    # 途径2: flbas 缺失/未匹配 -> 用 (in use) 标记行兜底
    if [ -z "${line}" ]; then
        line=$(printf '%s\n' "${idns}" | grep -iE 'lbaf[[:space:]]+[0-9]+[[:space:]]*:' | grep -i 'in use' | head -1)
    fi
    [ -n "${line}" ] || return 0
    ms=$(printf '%s\n'    "${line}" | sed -n 's/.*ms:[[:space:]]*\([0-9][0-9]*\).*/\1/p')
    lbads=$(printf '%s\n' "${line}" | sed -n 's/.*lbads:[[:space:]]*\([0-9][0-9]*\).*/\1/p')
    [ -n "${lbads}" ] || return 0
    printf '%s %s' "${ms:-0}" "$(awk -v n="${lbads}" 'BEGIN{printf "%d", 2^n}')"
}

capacity_bytes_to_nominal_gb() {   # <bytes>
    local bytes gb
    bytes="$1"
    case "${bytes}" in
        ''|*[!0-9]*) return 1 ;;
    esac
    gb=$(( bytes / 1000000000 ))
    # NVMe 厂商标称容量通常按 10GB 档展示；例如 7.68TB 真实字节数可能换算为
    # 7681GB，但配置与水位计算应使用标称口径 7680GB。
    if [ "${gb}" -ge 100 ]; then
        gb=$(( (gb / 10) * 10 ))
    fi
    printf '%s\n' "${gb}"
}

# 分类打印一行概览（含内核设备节点 + 当前 LBA 格式；框架要求: 元数据 ms:0 + 数据块 4096B）
# “内核设备”列即 nvme list 里的 Node，用于把 BDF 与 nvme list 输出对应起来
printf "%-16s %-8s %-18s %-16s %-18s %s\n" "PCI(BDF)" "态" "驱动" "内核设备(Node)" "当前LBA格式" "型号/说明"
printf -- "-----------------------------------------------------------------------------------------------------------\n"
for bdf in "${NVME_BDFS[@]}"; do
    [ -d "/sys/bus/pci/devices/${bdf}" ] || { log_warn "${bdf}: sysfs 无此设备，跳过"; continue; }
    drv=$(basename "$(readlink "/sys/bus/pci/devices/${bdf}/driver" 2>/dev/null)" 2>/dev/null)
    fmt="-"; node="-"
    case "${drv}" in
        nvme)
            state="内核态"; kernel_cnt=$((kernel_cnt+1))
            ndev=""
            [ -d "/sys/bus/pci/devices/${bdf}/nvme" ] && ndev=$(ls "/sys/bus/pci/devices/${bdf}/nvme/" 2>/dev/null | head -1)
            fmt="未知(读取失败)"
            if [ -n "${ndev}" ]; then
                node="/dev/${ndev}n1"
                if command -v blockdev >/dev/null 2>&1 && [ -b "${node}" ]; then
                    _cb=$(blockdev --getsize64 "${node}" 2>/dev/null || echo "")
                    _cap=$(capacity_bytes_to_nominal_gb "${_cb}" 2>/dev/null || true)
                    [ -n "${_cap}" ] && KCAPS+=("${_cap}")
                fi
                raw=$(current_lba_fmt "/dev/${ndev}n1")
                if [ -n "${raw}" ]; then
                    cms=${raw%% *}; cbytes=${raw##* }
                    # 框架目标: ms:0 且 数据块 4096B
                    if [ "${cms}" = "0" ] && [ "${cbytes}" = "4096" ]; then
                        fmt="ms0+${cbytes}B ✔"
                    else
                        fmt="ms${cms}+${cbytes}B(非目标)"
                    fi
                fi
            fi
            ;;
        uio_pci_generic) state="用户态"; user_cnt=$((user_cnt+1)); fmt="-(用户态)" ;;
        "")                       state="未绑定"; drv="<无>"; unbound_cnt=$((unbound_cnt+1)) ;;
        *)                        state="其它" ;;
    esac
    model=$(lspci -s "${bdf}" 2>/dev/null | sed 's/^[^:]*: //')
    printf "%-16s %-8s %-18s %-16s %-18s %s\n" "${bdf}" "${state}" "${drv}" "${node}" "${fmt}" "${model:-<未知>}"
done
echo

# =============================================================================
# 容量确认: 实测测试盘容量，与 config/disk.conf 的 CAPACITY_GB 对比；
#   --confirm-capacity 且交互终端时，可确认并写回 disk.conf。
#   (CAPACITY_GB 决定 GC/水位类 14/15/16/22 的 datasize 换算，务必与实测对齐)
# =============================================================================
update_capacity_in_conf() {   # <newcap>
    local newcap="$1" conf="${SCRIPT_DIR}/config/disk.conf" tmp
    [ -f "${conf}" ] || { log_err "找不到 ${conf}"; return 1; }
    tmp=$(mktemp) || return 1
    if grep -q '^CAPACITY_GB=' "${conf}"; then
        sed "s/^CAPACITY_GB=.*/CAPACITY_GB=${newcap}/" "${conf}" > "${tmp}"
    else
        cat "${conf}" > "${tmp}"; printf 'CAPACITY_GB=%s\n' "${newcap}" >> "${tmp}"
    fi
    cp "${tmp}" "${conf}" && rm -f "${tmp}" && log_ok "已更新 ${conf}: CAPACITY_GB=${newcap}" || { log_err "写回失败"; return 1; }
}

section "容量确认 (CAPACITY_GB)"
if [ "${#KCAPS[@]}" -eq 0 ]; then
    log_warn "无可读(内核态)盘，无法实测容量；如需检测请先切回 nvme: sudo ./disk_switch.sh to-kernel <bdf>"
else
    uniq_caps=$(printf '%s\n' "${KCAPS[@]}" | sort -un | tr '\n' ' ')
    ncap=$(printf '%s\n' "${KCAPS[@]}" | sort -un | grep -c .)
    conf_cap=$(sed -n 's/^CAPACITY_GB=\([0-9][0-9]*\).*/\1/p' "${SCRIPT_DIR}/config/disk.conf" 2>/dev/null | head -1)
    echo "  实测容量(十进制GB, 各内核态盘): ${KCAPS[*]}"
    echo "  disk.conf 当前 CAPACITY_GB:     ${conf_cap:-<未设>}"
    if [ "${ncap}" -gt 1 ]; then
        log_warn "各盘容量不一致(${uniq_caps})！测试盘应同容量，请确认是否放错盘。"
    else
        det="${KCAPS[0]}"
        if [ "${det}" = "${conf_cap}" ]; then
            log_ok "CAPACITY_GB=${conf_cap} 与实测一致。"
        else
            log_warn "不一致：实测 ${det}GB，disk.conf 为 ${conf_cap:-<未设>}。GC/水位类(14/15/16/22)按 CAPACITY_GB 换算，务必对齐！"
            echo "  建议改为: CAPACITY_GB=${det}"
            if [ "${CONFIRM_CAP}" = "1" ]; then
                if [ -t 0 ]; then
                    printf "  是否现在把 disk.conf 的 CAPACITY_GB 改为 %s ? [y/N] " "${det}" >&2
                    read -r ans
                    case "${ans}" in y|Y|yes|YES) update_capacity_in_conf "${det}" ;; *) log_info "未修改。" ;; esac
                else
                    log_info "(非交互环境，未自动改；请在交互终端运行: ./env_check.sh --confirm-capacity)"
                fi
            else
                log_info "(仅提示；如需确认写回，加 --confirm-capacity 运行)"
            fi
        fi
    fi
fi

# nvme list （仅列出内核态盘）
echo
echo "----- nvme list（原始输出，仅含内核态盘；按 Node 对应上表 BDF）-----"
if command -v nvme >/dev/null 2>&1; then
    nvme list 2>/dev/null || log_warn "nvme list 执行失败(可能需要 sudo)"
else
    log_warn "无 nvme-cli，跳过 nvme list"
fi

echo
if [ "${FAIL_COUNT}" -gt 0 ] 2>/dev/null; then
    echo "[ FAIL ] 环境检查完成"
elif [ "${WARN_COUNT}" -gt 0 ] 2>/dev/null; then
    echo "[ WARN ] 环境检查完成"
else
    log_ok "环境检查完成"
fi
