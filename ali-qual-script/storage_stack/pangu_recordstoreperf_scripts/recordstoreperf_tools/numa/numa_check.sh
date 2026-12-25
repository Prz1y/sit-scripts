#!/usr/bin/env bash
# =============================================================================
# numa_check.sh —— 检查本机 NUMA / NVMe 拓扑并给出每盘绑核建议
# -----------------------------------------------------------------------------
# 用途：recordstoreperf/SPDK 盘性能测试前，检查 NUMA 拓扑、盘所在 NUMA node，
#       并按“每盘 1 个物理核、避开 HT”给出 CPU 与 mask 推荐。
#
# 用法：
#   ./numa_check.sh                 # 检查所有数据盘(默认排除 root/boot 所在盘)
#   ./numa_check.sh -c 18           # 输入 CPU/core 编号，输出对应 CPU mask
#   ./numa_check.sh -c 10,13        # 输入多个 CPU/core 编号，输出合并后的 CPU mask
#   ./numa_check.sh --cores-per-disk 2  # 每块盘推荐 2 个物理核 (默认 1)
#   ./numa_check.sh --all           # 连系统盘一起检查
#   ./numa_check.sh --include-smt   # 推荐核包含超线程兄弟核(默认只选物理主核)
#   ./numa_check.sh --reserve 0,1   # 预留给 OS、不参与推荐的核 (默认预留 0)
#   ./numa_check.sh -o report.txt   # 同时写入文件
#
# 说明：只读 /sys 与 lsblk，普通用户即可运行；面向 Linux(海光/x86_64)，非 Linux 会退出。
# =============================================================================

# 保证在真正的 bash 下运行(而非 sh/dash 或 bash 的 POSIX 模式)——
# 本脚本用到数组、进程替换 >(...) 等 bash 特性；用 `sh xxx.sh` 调用会报语法错误。
if [ -z "${_NUMA_CHECK_REEXEC:-}" ]; then
    _NUMA_CHECK_REEXEC=1 exec bash "$0" "$@"
fi

set -o pipefail

case " $* " in
    *" -h "*|*" --help "*)
        sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
        exit 0
        ;;
esac

# ----------------------------- 参数默认值 -----------------------------------
CORES_PER_DISK=1          # 每块盘推荐的物理核数；recordstoreperf 默认每盘 1 核
CPU_SPEC=""               # -c/--cpu: CPU/core 编号转 mask 后直接退出
INCLUDE_ALL=false         # 是否包含系统盘
INCLUDE_SMT=false         # 是否包含超线程兄弟核
RESERVE_SPEC="0"          # 预留核 (逗号/区间)
OUT_FILE=""               # 额外输出文件

usage() {
    sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
    exit "${1:-0}"
}

# 取选项参数，缺失即报错——避免 `-c`/`--reserve`/`-o` 位于末尾时 `shift 2` 越界，
# 导致 $# 不变、$1 不变而陷入死循环。
need_val() { [ $# -ge 2 ] || { echo "错误: 选项 $1 需要一个参数" >&2; exit 2; }; }

while [ $# -gt 0 ]; do
    case "$1" in
        -c|--cpu|--core)  need_val "$@"; CPU_SPEC="$2"; shift 2 ;;
        --cores-per-disk) need_val "$@"; CORES_PER_DISK="$2"; shift 2 ;;
        --all)            INCLUDE_ALL=true; shift ;;
        --include-smt)    INCLUDE_SMT=true; shift ;;
        --reserve)        need_val "$@"; RESERVE_SPEC="$2"; shift 2 ;;
        -o|--output)      need_val "$@"; OUT_FILE="$2"; shift 2 ;;
        -h|--help)        usage 0 ;;
        *) echo "未知参数: $1" >&2; usage 2 ;;
    esac
done

if ! [[ "$CORES_PER_DISK" =~ ^[0-9]+$ ]] || [ "$CORES_PER_DISK" -lt 1 ]; then
    echo "错误: -c 需为正整数" >&2; exit 2
fi

# 输出重定向 (同时打屏 + 落盘)。
# 记录 tee 的 PID，并在退出时关闭 fd 后 wait —— 否则脚本结束时不等待 tee 冲刷，
# 进程替换子进程可能来不及写完，报告文件末尾几行(含“报告已写入”)会丢失。
if [ -n "$OUT_FILE" ]; then
    exec > >(tee "$OUT_FILE") 2>&1
    TEE_PID=$!
    trap 'exec 1>&- 2>&-; [ -n "${TEE_PID:-}" ] && wait "$TEE_PID" 2>/dev/null' EXIT
fi

# ----------------------------- 通用小工具 -----------------------------------

# 展开 "0-3,8,10-11" -> "0 1 2 3 8 10 11"
expand_list() {
    local spec="$1" part a b i out=""
    [ -z "$spec" ] && return 0
    local IFS=','
    for part in $spec; do
        part="${part//[[:space:]]/}"
        [ -z "$part" ] && continue
        if [[ "$part" == *-* ]]; then
            a="${part%%-*}"; b="${part##*-}"
            for ((i = a; i <= b; i++)); do out+="$i "; done
        else
            out+="$part "
        fi
    done
    echo "$out"
}

# 将一组 CPU id 转为 core mask (大整数安全，支持 core id > 63)
cpus_to_mask() {
    local -a words=()
    local id w bit i n hex=""
    for id in "$@"; do
        w=$(( id / 32 )); bit=$(( id % 32 ))
        while [ "${#words[@]}" -le "$w" ]; do words+=(0); done
        words[$w]=$(( ${words[$w]} | (1 << bit) ))
    done
    n=${#words[@]}
    [ "$n" -eq 0 ] && { echo "0x0"; return; }
    for (( i = n - 1; i >= 0; i-- )); do
        if [ -z "$hex" ]; then hex=$(printf "%x" "${words[$i]}")
        else hex+=$(printf "%08x" "${words[$i]}"); fi
    done
    echo "0x${hex}"
}

print_cpu_mask() {   # <cpu-list-spec>
    local spec="$1" cpu cpus=() mask
    for cpu in $(expand_list "$spec"); do
        if ! [[ "$cpu" =~ ^[0-9]+$ ]]; then
            echo "错误: 非法 CPU/core 编号: ${cpu}" >&2
            return 2
        fi
        cpus+=("$cpu")
    done
    if [ "${#cpus[@]}" -eq 0 ]; then
        echo "错误: 缺少 CPU/core 编号" >&2
        return 2
    fi
    mask=$(cpus_to_mask "${cpus[@]}")
    echo "CPU/core: ${cpus[*]}"
    echo "CPU mask: ${mask}"
}

if [ -n "${CPU_SPEC}" ]; then
    print_cpu_mask "${CPU_SPEC}"
    exit $?
fi

if [ ! -d /sys/class/nvme ]; then
    echo "错误: 未找到 /sys/class/nvme，本脚本仅支持 Linux 且需存在 NVMe 设备。" >&2
    exit 1
fi

read_sys() { [ -r "$1" ] && tr -d '\0' < "$1" 2>/dev/null || echo ""; }

human_size() {  # 入参: 字节数
    local b="$1"
    [ -z "$b" ] || ! [[ "$b" =~ ^[0-9]+$ ]] && { echo "?"; return; }
    awk -v b="$b" 'BEGIN{
        split("B KB MB GB TB PB",u," "); i=1;
        while (b>=1024 && i<6){b/=1024;i++}
        printf (b==int(b)?"%d%s":"%.1f%s"), b, u[i]
    }'
}

# 从给定 cpulist(如 "0-15,64-79" 或空格/逗号列表) 计算“可用推荐核池”:
# 默认只保留每个物理核的主线程(去 HT)，减去预留核，保序。与具体 CPU/拓扑无关，
# SMT 布局完全依据 sysfs 的 thread_siblings_list 判定 —— 兼容有/无 SMT、任意核编号。
pool_from_cpulist() {
    local cpulist="$1" cpu sib min keep=() reserved
    reserved=" $(expand_list "$RESERVE_SPEC") "
    for cpu in $(expand_list "$cpulist"); do
        [[ "$reserved" == *" $cpu "* ]] && continue          # 预留核跳过
        if ! $INCLUDE_SMT; then
            sib="/sys/devices/system/cpu/cpu${cpu}/topology/thread_siblings_list"
            if [ -r "$sib" ]; then
                min=$(expand_list "$(read_sys "$sib")" | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -n | head -1)
                # 只保留兄弟组里最小的那个(物理核主线程)；min 为空则不误删(容错)
                [ -n "$min" ] && [ "$cpu" != "$min" ] && continue
            fi
        fi
        keep+=("$cpu")
    done
    echo "${keep[@]}"
}

# 全部在线 CPU 的 id 列表(逗号分隔)——用于无 NUMA node 目录时兜底
online_cpus() {
    local c out=""
    for c in /sys/devices/system/cpu/cpu[0-9]*; do
        [ -e "$c/topology" ] || [ -e "$c/online" ] || [ -d "$c" ] || continue
        out+="${c##*/cpu} "
    done
    [ -z "$out" ] && { local n; n=$(nproc 2>/dev/null || echo 1); out=$(seq -s' ' 0 $((n-1))); }
    echo "$out" | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -n | tr '\n' ',' | sed 's/,$//'
}

# 给定一组核，返回它们的 HT 兄弟线程(排除自身)——用于证明已避开同物理核的 HT
ht_partners() {
    local c partner sib out=""
    for c in "$@"; do
        sib="/sys/devices/system/cpu/cpu${c}/topology/thread_siblings_list"
        [ -r "$sib" ] || continue
        for partner in $(expand_list "$(read_sys "$sib")"); do
            [ "$partner" != "$c" ] && out+="$partner "
        done
    done
    echo "$out" | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -nu | tr '\n' ',' | sed 's/,$//'
}

# ----------------------------- 拓扑摘要 -------------------------------------

# 拓扑检查依赖关联数组(declare -A)，需 bash 4+；纯 -c mask 转换不依赖。
if [ "${BASH_VERSINFO:-0}" -lt 4 ]; then
    echo "错误: NUMA 拓扑检查需要 bash 4+ (当前 ${BASH_VERSION:-未知})。请用较新的 bash 运行。" >&2
    exit 1
fi

declare -A NODE_POOL     # node -> "cpu cpu ..." (可推荐物理核)
declare -A NODE_RAW      # node -> 原始 cpulist (含 HT)
declare -A NODE_CURSOR   # node -> 已分配游标 (同 node 多盘错开)
declare -A NODE_ALLOC    # node -> 已累计分配的核数 (判断是否超订)

vendor=$(lscpu 2>/dev/null | awk -F: '/^[[:space:]]*Vendor ID:/{sub(/^[^:]*:[[:space:]]*/,"");print;exit}')
model=$(lscpu 2>/dev/null | awk -F: '/^[[:space:]]*Model name:/{sub(/^[^:]*:[[:space:]]*/,"");print;exit}')
sockets=$(lscpu 2>/dev/null | awk -F: '/^[[:space:]]*Socket\(s\):/{gsub(/[[:space:]]/,"",$2);print $2;exit}')

# 枚举真实存在的 NUMA node (兼容任意 node 数 / 非连续编号)
node_dirs=()
for d in /sys/devices/system/node/node[0-9]*; do [ -e "$d/cpulist" ] && node_dirs+=("$d"); done
have_nodes=false; [ "${#node_dirs[@]}" -gt 0 ] && have_nodes=true
nnodes=${#node_dirs[@]}; [ "$nnodes" -eq 0 ] && nnodes=1

echo "==================================================================="
echo " NUMA / NVMe 绑核检查报告   ($(date '+%Y-%m-%d %H:%M:%S')  $(hostname))"
echo "==================================================================="
echo "CPU 厂商 : ${vendor:-未知}"
echo "CPU 型号 : ${model:-未知}"
echo "Socket 数: ${sockets:-?}    NUMA node 数: ${nnodes}"
if [[ "${vendor}" == *Hygon* || "${model}" == *Hygon* ]]; then
    echo "平台     : 检测到海光(Hygon) —— Zen 芯粒架构，注意跨 die/跨 socket 惩罚"
fi
if [ -n "$sockets" ] && [ "$sockets" -gt 0 ] 2>/dev/null; then
    echo "NPS 推断 : 约 $(( nnodes / sockets )) node/socket (以 BIOS 实际 NPS 为准)"
fi

echo
echo "----- 1) NUMA 拓扑：各 node 的核分布 (推荐池已扣除预留核: ${RESERVE_SPEC}) -----"
all_raw=""
if $have_nodes; then
    for d in "${node_dirs[@]}"; do
        node=$(basename "$d"); node=${node#node}
        full=$(read_sys "$d/cpulist")
        NODE_RAW[$node]="$full"
        NODE_POOL[$node]="$(pool_from_cpulist "$full")"
        NODE_CURSOR[$node]=0
        all_raw+="${full},"
        printf "  node%-2s  全部核: %-26s  可推荐物理核: %s\n" \
            "$node" "${full:-?}" "${NODE_POOL[$node]:-无}"
    done
else
    echo "  (未检测到 NUMA node 目录：可能 BIOS 关闭 NUMA / 单节点 / 虚机 —— 按全核统一推荐)"
    all_raw="$(online_cpus)"
fi
# 合成 'all' 池：供 numa_node=-1 或无 NUMA 系统兜底，且带独立游标(多盘不撞车)
NODE_RAW[all]="$all_raw"
NODE_POOL[all]="$(pool_from_cpulist "$all_raw")"
NODE_CURSOR[all]=0
$have_nodes || printf "  全部可推荐物理核: %s\n" "${NODE_POOL[all]:-无}"

echo
echo "----- NUMA distance 矩阵 (numactl -H) -----"
if command -v numactl >/dev/null 2>&1; then
    numactl -H 2>/dev/null | grep -A "$((nnodes + 1))" 'node distances' || echo "  (无法获取)"
else
    echo "  (未安装 numactl，跳过；建议安装以查看跨 node 代价)"
fi

# ----------------------- 判定某 nvme 控制器是否系统盘 -----------------------
is_system_ctrl() {
    local ctrl="$1" ns mp
    command -v lsblk >/dev/null 2>&1 || return 1
    for ns in /dev/${ctrl}n*; do
        [ -b "$ns" ] || continue
        # 该 namespace 及其所有子设备(分区/lvm/md)的挂载点
        while read -r mp; do
            case "$mp" in
                /|/boot|/boot/*|"[SWAP]") return 0 ;;
            esac
        done < <(lsblk -rno MOUNTPOINT "$ns" 2>/dev/null)
    done
    return 1
}

recordstoreperf_bdf() {   # sysfs BDF: 0000:41:00.0 -> recordstoreperf BDF: 0000:41:00.00
    local bdf="$1"
    [ -n "$bdf" ] || { echo ""; return; }
    echo "${bdf}0"
}

# ----------------------- 从 node 池分配 N 个核 ------------------------------
# 把 numa_node 映射到实际使用的池 key：真实且已知的 node 用自己，其余(-1/未知)归到 'all'
pool_key_for() {
    local node="$1"
    if [ "$node" != "-1" ] && [ -n "${NODE_POOL[$node]+x}" ]; then echo "$node"; else echo "all"; fi
}

# 注意: 结果写入全局 ALLOC_CORES，而非 echo —— 因为本函数要更新 NODE_CURSOR/OVERSUB，
# 若用 $(alloc_cores) 命令替换调用会进子 shell，游标更新丢失，导致同 node 多盘拿到相同核。
alloc_cores() {   # 入参: node ; 结果 -> $ALLOC_CORES (空格分隔)
    local node="$1" key pool cur i out=() n
    local -a arr
    key="$(pool_key_for "$node")"
    pool="${NODE_POOL[$key]}"
    read -r -a arr <<< "$pool"
    n=${#arr[@]}
    if [ "$n" -eq 0 ]; then ALLOC_CORES=""; return; fi
    cur=${NODE_CURSOR[$key]:-0}
    for ((i = 0; i < CORES_PER_DISK; i++)); do
        out+=("${arr[$(( (cur + i) % n ))]}")
    done
    # 更新游标：无论真实 node 还是 'all'，都推进，保证同池多盘不撞车
    NODE_CURSOR[$key]=$(( (cur + CORES_PER_DISK) % n ))
    # 累计分配核数超过池容量即为超订(含整环复用)，需告警
    NODE_ALLOC[$key]=$(( ${NODE_ALLOC[$key]:-0} + CORES_PER_DISK ))
    [ "${NODE_ALLOC[$key]}" -gt "$n" ] && [[ " $OVERSUB " != *" $key "* ]] && OVERSUB="$OVERSUB $key"
    ALLOC_CORES="${out[*]}"
}

# ----------------------------- 盘拓扑与绑核建议 ------------------------------
OVERSUB=""
declare -a DISK_CTRLS=()
declare -a DISK_BDFS=()
declare -a DISK_RSBDFS=()
declare -a DISK_NODES=()
declare -a DISK_MODELS=()
declare -a DISK_SERIALS=()
declare -a DISK_NS=()
declare -a DISK_SIZES=()
declare -a DISK_LINKS=()
declare -a DISK_ROLES=()
declare -a REC_CPUS=()
declare -a REC_MASKS=()
declare -a REC_KEYS=()

echo
echo "==================================================================="
echo " 2) NVMe 盘 NUMA 拓扑 (默认排除系统盘)"
echo "==================================================================="
printf "  %-8s %-14s %-15s %-6s %-10s %-12s %s\n" "控制器" "角色" "BDF" "node" "容量" "PCIe" "型号/序列号"

count=0
for cdir in /sys/class/nvme/nvme[0-9]*; do
    [ -e "$cdir" ] || continue
    ctrl=$(basename "$cdir")

    # 角色判定
    role="DATA"
    if is_system_ctrl "$ctrl"; then
        role="SYSTEM"
        $INCLUDE_ALL || { continue; }   # 默认排除系统盘
    fi

    bdf=$(basename "$(readlink -f "$cdir/device" 2>/dev/null)")
    rsbdf=$(recordstoreperf_bdf "$bdf")
    nnode=$(read_sys "$cdir/device/numa_node"); nnode=${nnode:--1}
    mdl=$(read_sys "$cdir/model" | sed 's/ *$//')
    ser=$(read_sys "$cdir/serial" | sed 's/ *$//')
    lspd=$(read_sys "$cdir/device/current_link_speed")
    lwid=$(read_sys "$cdir/device/current_link_width")

    # 容量: 累加各 namespace (/sys/block/<ns>/size 单位 512B)
    bytes=0
    nslist=""
    for nsd in "$cdir"/${ctrl}n[0-9]*; do
        [ -e "$nsd" ] || continue
        ns=$(basename "$nsd"); nslist+="$ns "
        sz=$(read_sys "/sys/block/$ns/size")
        [[ "$sz" =~ ^[0-9]+$ ]] && bytes=$(( bytes + sz * 512 ))
    done

    size_h=$(human_size "$bytes")
    link="${lspd:-?} x${lwid:-?}"
    ndisp="$nnode"; [ "$nnode" = "-1" ] && ndisp="-1?"
    printf "  %-8s %-14s %-15s %-6s %-10s %-12s %s / %s\n" \
        "$ctrl" "$role" "${bdf:-?}" "$ndisp" "$size_h" "$link" "${mdl:-?}" "${ser:-?}"

    DISK_CTRLS+=("$ctrl")
    DISK_BDFS+=("$bdf")
    DISK_RSBDFS+=("$rsbdf")
    DISK_NODES+=("$nnode")
    DISK_MODELS+=("$mdl")
    DISK_SERIALS+=("$ser")
    DISK_NS+=("${nslist:-无}")
    DISK_SIZES+=("$size_h")
    DISK_LINKS+=("$link")
    DISK_ROLES+=("$role")
    count=$((count + 1))
done

echo
echo "==================================================================="
if [ "$count" -eq 0 ]; then
    echo " 未发现数据盘 (系统盘默认已排除，可加 --all 查看全部)。"
else
    echo " 3) 推荐绑核 (每盘 ${CORES_PER_DISK} 个物理核; SMT兄弟核: $($INCLUDE_SMT && echo 含 || echo 不含))"
    echo "==================================================================="
    printf "  %-8s %-15s %-6s %-16s %-18s %s\n" "控制器" "BDF" "node" "推荐CPU" "CPU mask" "说明"

    for ((idx = 0; idx < count; idx++)); do
        ctrl="${DISK_CTRLS[$idx]}"
        bdf="${DISK_BDFS[$idx]}"
        nnode="${DISK_NODES[$idx]}"
        alloc_cores "$nnode"; cores="$ALLOC_CORES"
        mask=$(cpus_to_mask $cores)
        clist=$(echo "$cores" | tr ' ' ',' | sed 's/,$//')
        key="$(pool_key_for "$nnode")"
        note="node${nnode} 本地物理核"
        [ "$nnode" = "-1" ] && note="node未知，按全核池兜底"
        [ -z "$cores" ] && note="无可用推荐核"
        REC_CPUS+=("$clist")
        REC_MASKS+=("$mask")
        REC_KEYS+=("$key")
        printf "  %-8s %-15s %-6s %-16s %-18s %s\n" \
            "$ctrl" "${bdf:-?}" "$nnode" "${clist:-无}" "$mask" "$note"
    done

    echo
    echo "----- 每盘详细说明 -----"
    for ((idx = 0; idx < count; idx++)); do
        ctrl="${DISK_CTRLS[$idx]}"
        bdf="${DISK_BDFS[$idx]}"
        rsbdf="${DISK_RSBDFS[$idx]}"
        nnode="${DISK_NODES[$idx]}"
        cores="${REC_CPUS[$idx]}"
        mask="${REC_MASKS[$idx]}"
        key="${REC_KEYS[$idx]}"
        echo
        echo "[$ctrl]"
        printf "   sysfs BDF             : %s\n" "${bdf:-?}"
        printf "   recordstoreperf BDF   : %s\n" "${rsbdf:-?}"
        printf "   NUMA node             : %s\n" "$nnode"
        printf "   node 可推荐物理核      : %s\n" "${NODE_POOL[$key]:-无}"
        printf "   推荐绑核 CPU           : %s\n" "${cores:-无}"
        printf "   推荐 CPU mask          : %s\n" "$mask"
        if ! $INCLUDE_SMT && [ -n "$cores" ]; then
            ht=$(ht_partners $(echo "$cores" | tr ',' ' '))
            printf "   已避开 HT 兄弟线程     : %s\n" "${ht:-无}"
        fi
    done

    echo
    echo "----- disk.conf 推荐片段 (按当前发现顺序；请按实际测试计划取舍) -----"
    echo "NUMA_MODE=on"
    echo "SERIAL_DISK=\"${DISK_BDFS[0]}\""
    echo "SERIAL_CPU=\"${REC_MASKS[0]}\""
    if [ "$count" -gt 1 ]; then
        parallel_disks=""
        parallel_cpus=""
        for ((idx = 1; idx < count; idx++)); do
            parallel_disks+="${DISK_BDFS[$idx]} "
            parallel_cpus+="${REC_MASKS[$idx]} "
        done
        parallel_disks=$(echo "$parallel_disks" | sed 's/[[:space:]]*$//')
        parallel_cpus=$(echo "$parallel_cpus" | sed 's/[[:space:]]*$//')
        echo "PARALLEL_DISKS=\"${parallel_disks}\""
        echo "PARALLEL_CPUS=\"${parallel_cpus}\""
    else
        echo "PARALLEL_DISKS=\"\""
        echo "PARALLEL_CPUS=\"\""
    fi

    echo
    echo "共 $count 块盘。绑核前请确认: numa_balancing=0、governor=performance、"
    echo "大页已在对应 node 预留，且测试启动进程/IO线程/盘/大页尽量同 node。"
fi
[ -n "$OVERSUB" ] && echo " ⚠ 警告: node[$OVERSUB] 上盘数×核数超过可用核，出现核复用，建议减小 -c 或分批测试。"
[ -n "$OUT_FILE" ] && echo " 报告已写入: $OUT_FILE"
echo "==================================================================="
