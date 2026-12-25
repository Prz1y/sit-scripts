#!/bin/bash
# =============================================================================
# run_orchestrate.sh —— 按 config/disk.conf 编排 串行/并行 测试
# -----------------------------------------------------------------------------
# 模型（详见 config/disk.conf）:
#   盘切分: 1 块专用串行盘(SERIAL_DISK) + N 块并行盘(PARALLEL_DISKS)
#   顺序:   先串行(阶段一) 后并行(阶段二)
#     阶段一: 串行 case 在 SERIAL_DISK 上依次跑
#     阶段二: 并行 case 按 round-robin 打散到 PARALLEL_DISKS，各盘并行、盘内顺序
#   每个 case 只跑一遍；每盘可绑核；只配 1 块盘时全部顺序跑。
#   串行 case = 默认套件(baseline) 中未标记为“编排并行”的 case。
#   每盘每次 run 的 recordstoreperf 从独立 workdir 启动，固定名称日志不会跨盘冲突。
#
# 用法:
#   sudo ./run_orchestrate.sh                 # 用 config/disk.conf
#   sudo ./run_orchestrate.sh --conf other.conf
#   ./run_orchestrate.sh --dry-run            # 只打印“预打散”分配计划，不执行
#   sudo ./run_orchestrate.sh --quick         # 传给 run_tests.sh 的 --quick(每 case 1 组合)
#   sudo ./run_orchestrate.sh --resume        # 续测: 各盘自动跳过上次已 FINISHED 的 case
#                                             #   (被杀/中断后重跑；case 级续测，未跑完的 case 会整段重来)
#   sudo ./run_orchestrate.sh --stop          # 停止当前工具目录下正在执行的编排/测试任务
#
# 长时运行请用 nohup。
# =============================================================================

if [ -z "${BASH_VERSION:-}" ] || shopt -qo posix 2>/dev/null; then
    exec bash "$0" "$@"
fi
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || pwd)"
ORIG_ARGS=("$@")
[ -f "${SCRIPT_DIR}/lib/perf_lib.sh" ] && source "${SCRIPT_DIR}/lib/perf_lib.sh"
if ! declare -f log_info >/dev/null 2>&1; then
    log_info(){ echo "[INFO] $*"; }; log_ok(){ echo "[ OK ] $*"; }
    log_warn(){ echo "[WARN] $*"; }; log_err(){ echo "[FAIL] $*"; }
fi

RESULTS_DIR="${SCRIPT_DIR}/results"
ORCH_LOCK_DIR="${RESULTS_DIR}/.orchestrate.lock"
PID_REGISTRY="${RESULTS_DIR}/.running_pids.tsv"
ORCH_LOCK_HELD=0

pid_alive() {   # <pid>
    local pid="$1"
    [ -n "${pid}" ] || return 1
    kill -0 "${pid}" >/dev/null 2>&1
}

read_lock_pid() {   # <lock-dir>
    local info="$1/info"
    [ -f "${info}" ] || return 1
    sed -n 's/^PID=//p' "${info}" | head -1
}

print_lock_info() {   # <lock-dir>
    local info="$1/info"
    [ -f "${info}" ] && sed 's/^/  /' "${info}"
}

active_local_test_processes() {
    local pids pid
    pids=$(collect_orchestrate_related_pids)
    [ -n "${pids}" ] || return 0
    while IFS= read -r pid; do
        [ -n "${pid}" ] || continue
        echo "${pid} $(process_cmdline "${pid}")"
    done <<< "${pids}"
}

process_cmdline() {   # <pid>
    local pid="$1" cmd
    cmd=$(tr '\0' ' ' < "/proc/${pid}/cmdline" 2>/dev/null)
    [ -n "${cmd}" ] || cmd=$(ps -p "${pid}" -o args= 2>/dev/null || true)
    printf '%s\n' "${cmd:-<unknown>}"
}

process_cwd() {   # <pid>
    readlink "/proc/$1/cwd" 2>/dev/null || true
}

path_under_script_dir() {   # <path>
    local path="$1"
    case "${path}" in
        "${SCRIPT_DIR}"|"${SCRIPT_DIR}"/*) return 0 ;;
        *) return 1 ;;
    esac
}

pid_has_root_context() {   # <pid> <args>
    local pid="$1" args="$2" cwd
    case "${args}" in
        *"${SCRIPT_DIR}"*|*"${RESULTS_DIR}"*) return 0 ;;
    esac
    cwd=$(process_cwd "${pid}")
    path_under_script_dir "${cwd}"
}

is_orchestrate_related_cmd() {   # <args>
    local args="$1"
    case "${args}" in
        *run_orchestrate.sh*|*run_tests.sh*|*run_quick_tests.sh*|*run_parallel_tests.sh*) return 0 ;;
        *recordstoreperf*) return 0 ;;
        tee\ *"${RESULTS_DIR}"*|*/tee\ *"${RESULTS_DIR}"*) return 0 ;;
        *) return 1 ;;
    esac
}

registry_active_pids() {
    [ -f "${PID_REGISTRY}" ] || return 0
    awk -F'\t' '
        $2 == "START" { active[$3] = 1 }
        $2 == "END" { delete active[$3] }
        END { for (pid in active) print pid }
    ' "${PID_REGISTRY}" 2>/dev/null
}

registry_context_dirs() {
    [ -f "${PID_REGISTRY}" ] || return 0
    awk -F'\t' '
        $2 == "START" && $7 != "" && $7 != "-" { print $7 }
    ' "${PID_REGISTRY}" 2>/dev/null | sort -u
}

registry_context_process_pids() {
    local dirs dir pid ppid args
    dirs=$(registry_context_dirs)
    [ -n "${dirs}" ] || return 0
    ps -eo pid=,ppid=,args= 2>/dev/null | while read -r pid ppid args; do
        [ -n "${pid}" ] || continue
        case "${args}" in *"--stop"*) continue ;; esac
        is_orchestrate_related_cmd "${args}" || continue
        while IFS= read -r dir; do
            [ -n "${dir}" ] || continue
            case "${args}" in
                *"${dir}"*|"${dir}"/*)
                    printf '%s\n' "${pid}"
                    break
                    ;;
            esac
        done <<< "${dirs}"
    done
}

current_invocation_pids() {
    local pid="$$" ppid
    while [ -n "${pid}" ] && [ "${pid}" -gt 1 ] 2>/dev/null; do
        printf '%s\n' "${pid}"
        ppid=$(ps -p "${pid}" -o ppid= 2>/dev/null | awk '{print $1}')
        [ -n "${ppid}" ] || break
        pid="${ppid}"
    done
}

collect_orchestrate_related_pids() {
    local pid ppid args lock_pid self_pids cmd
    self_pids=" $(current_invocation_pids | tr '\n' ' ') "
    {
        lock_pid=$(read_lock_pid "${ORCH_LOCK_DIR}" || true)
        if pid_alive "${lock_pid}"; then
            printf '%s\n' "${lock_pid}"
        fi

        registry_active_pids | while IFS= read -r pid; do
            [ -n "${pid}" ] || continue
            case "${self_pids}" in *" ${pid} "*) continue ;; esac
            pid_alive "${pid}" || continue
            cmd=$(process_cmdline "${pid}")
            is_orchestrate_related_cmd "${cmd}" || continue
            printf '%s\n' "${pid}"
        done

        registry_context_process_pids

        ps -eo pid=,ppid=,args= 2>/dev/null | while read -r pid ppid args; do
            [ -n "${pid}" ] || continue
            case "${self_pids}" in *" ${pid} "*) continue ;; esac
            case "${args}" in *"--stop"*) continue ;; esac
            is_orchestrate_related_cmd "${args}" || continue
            pid_has_root_context "${pid}" "${args}" || continue
            printf '%s\n' "${pid}"
        done
    } | awk '$1 ~ /^[0-9]+$/ && $1 > 1' | sort -n -u
}

collect_descendant_pids() {   # <seed-pids...>
    local all=" $* " changed=1 pid ppid args
    [ "$#" -gt 0 ] || return 0
    while [ "${changed}" = "1" ]; do
        changed=0
        while read -r pid ppid args; do
            [ -n "${pid}" ] || continue
            case "${all}" in
                *" ${pid} "*) continue ;;
            esac
            case "${all}" in
                *" ${ppid} "*)
                    all="${all}${pid} "
                    changed=1
                    ;;
            esac
        done < <(ps -eo pid=,ppid=,args= 2>/dev/null)
    done
    printf '%s\n' ${all} | awk '$1 ~ /^[0-9]+$/ && $1 > 1' | sort -n -u
}

stop_running_orchestrate() {
    local seeds all pid alive lock_pid round found_any=0
    if [ "$(id -u)" -ne 0 ]; then
        log_err "--stop 需要 root，请使用 sudo ./run_orchestrate.sh --stop"
        return 1
    fi

    for round in 1 2 3; do
        seeds=$(collect_orchestrate_related_pids)
        if [ -n "${seeds}" ]; then
            all=$(collect_descendant_pids ${seeds})
        else
            all=""
        fi

        [ -n "${all}" ] || break
        found_any=1

        echo "将停止以下编排/测试相关进程(第 ${round} 轮):"
        while IFS= read -r pid; do
            [ -n "${pid}" ] || continue
            [ "${pid}" = "$$" ] && continue
            kill -0 "${pid}" >/dev/null 2>&1 || continue
            echo "  PID ${pid}: $(process_cmdline "${pid}")"
        done <<< "${all}"

        while IFS= read -r pid; do
            [ -n "${pid}" ] || continue
            [ "${pid}" = "$$" ] && continue
            kill -0 "${pid}" >/dev/null 2>&1 && kill "${pid}" 2>/dev/null || true
        done <<< "$(printf '%s\n' "${all}" | sort -rn)"

        sleep 2

        alive=""
        while IFS= read -r pid; do
            [ -n "${pid}" ] || continue
            [ "${pid}" = "$$" ] && continue
            if kill -0 "${pid}" >/dev/null 2>&1; then
                alive="${alive} ${pid}"
            fi
        done <<< "${all}"

        if [ -n "${alive}" ]; then
            log_warn "以下进程未响应 TERM，继续 KILL:${alive}"
            for pid in ${alive}; do
                [ "${pid}" = "$$" ] && continue
                kill -9 "${pid}" 2>/dev/null || true
            done
            sleep 1
        fi
    done

    seeds=$(collect_orchestrate_related_pids)
    if [ -n "${seeds}" ]; then
        log_warn "仍发现编排/测试相关进程，可能需要再次执行 --stop 或手动确认:"
        while IFS= read -r pid; do
            [ -n "${pid}" ] || continue
            echo "  PID ${pid}: $(process_cmdline "${pid}")"
        done <<< "${seeds}"
        return 1
    fi

    if [ "${found_any}" = "0" ]; then
        log_ok "未发现当前工具目录下正在执行的编排/测试任务"
        lock_pid=$(read_lock_pid "${ORCH_LOCK_DIR}" || true)
        if [ -d "${ORCH_LOCK_DIR}" ] && ! pid_alive "${lock_pid}"; then
            log_warn "发现 stale orchestrate 锁(PID=${lock_pid:-未知} 已不存在)，清理锁目录"
            rm -f "${ORCH_LOCK_DIR}/info" 2>/dev/null || true
            rmdir "${ORCH_LOCK_DIR}" 2>/dev/null || true
        fi
        return 0
    fi

    lock_pid=$(read_lock_pid "${ORCH_LOCK_DIR}" || true)
    if [ -d "${ORCH_LOCK_DIR}" ] && ! pid_alive "${lock_pid}"; then
        rm -f "${ORCH_LOCK_DIR}/info" 2>/dev/null || true
        rmdir "${ORCH_LOCK_DIR}" 2>/dev/null || true
    fi

    log_ok "停止命令已执行。建议随后运行: sudo ./env_check.sh --clean-stale-hugepages && sudo ./env_check.sh"
}

acquire_orchestrate_lock() {
    local old_pid active
    [ "${DRY_RUN}" = "1" ] && return 0

    mkdir -p "${RESULTS_DIR}" || { log_err "无法创建 results 目录: ${RESULTS_DIR}"; exit 1; }
    if mkdir "${ORCH_LOCK_DIR}" 2>/dev/null; then
        ORCH_LOCK_HELD=1
    else
        old_pid=$(read_lock_pid "${ORCH_LOCK_DIR}" || true)
        if pid_alive "${old_pid}"; then
            log_err "检测到上一轮 run_orchestrate 仍在运行，禁止启动新的编排/续测"
            echo "锁目录: ${ORCH_LOCK_DIR}"
            print_lock_info "${ORCH_LOCK_DIR}"
            echo
            echo "请等待上一轮 run_orchestrate 完全退出后，再执行 --resume / --rerun-failed。"
            exit 2
        fi

        active=$(active_local_test_processes)
        if [ -n "${active}" ]; then
            log_err "发现 stale orchestrate 锁，但仍有本工具目录下的测试进程在运行，禁止启动新的编排"
            echo "锁目录: ${ORCH_LOCK_DIR}"
            print_lock_info "${ORCH_LOCK_DIR}"
            echo "仍在运行的测试进程:"
            printf '%s\n' "${active}" | sed 's/^/  /'
            echo
            echo "请等待这些进程退出，或人工确认并停止后再执行续测/重跑。"
            exit 2
        fi

        log_warn "发现 stale orchestrate 锁(PID=${old_pid:-未知} 已不存在)，自动清理后继续"
        rm -f "${ORCH_LOCK_DIR}/info" 2>/dev/null || true
        rmdir "${ORCH_LOCK_DIR}" 2>/dev/null || {
            log_err "无法清理 stale orchestrate 锁: ${ORCH_LOCK_DIR}"
            exit 2
        }
        mkdir "${ORCH_LOCK_DIR}" || { log_err "无法创建 orchestrate 锁: ${ORCH_LOCK_DIR}"; exit 2; }
        ORCH_LOCK_HELD=1
    fi

    {
        echo "PID=$$"
        echo "START_TIME=$(date '+%F %T')"
        echo "CMD=$0 ${ORIG_ARGS[*]-}"
        echo "CONF=${CONF}"
        echo "MODE=$( [ -n "${QUICK_FLAG}" ] && printf quick || printf formal )$( [ -n "${RESUME_FLAG}" ] && printf ' resume' )"
    } > "${ORCH_LOCK_DIR}/info"
}

release_orchestrate_lock() {
    [ "${ORCH_LOCK_HELD}" = "1" ] || return 0
    local lock_pid
    lock_pid=$(read_lock_pid "${ORCH_LOCK_DIR}" || true)
    if [ "${lock_pid}" = "$$" ]; then
        rm -f "${ORCH_LOCK_DIR}/info" 2>/dev/null || true
        rmdir "${ORCH_LOCK_DIR}" 2>/dev/null || true
    fi
}

trap release_orchestrate_lock EXIT

CONF="${SCRIPT_DIR}/config/disk.conf"
DRY_RUN=0
STOP_ONLY=0
QUICK_FLAG=""
RESUME_FLAG=""
while [ $# -gt 0 ]; do
    case "$1" in
        --conf)    shift; CONF="${1:-}" ;;
        --conf=*)  CONF="${1#*=}" ;;
        --dry-run) DRY_RUN=1 ;;
        --stop)    STOP_ONLY=1 ;;
        --quick)   QUICK_FLAG="--quick" ;;
        --resume)  RESUME_FLAG="--resume" ;;   # 续测: 各盘跳过上次已 FINISHED 的 case
        -h|--help) awk 'NR >= 3 { if ($0 !~ /^#/) exit; sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
        *) log_err "未知选项: $1 (见 --help)"; exit 2 ;;
    esac
    shift
done

if [ "${STOP_ONLY}" = "1" ]; then
    stop_running_orchestrate
    exit $?
fi

acquire_orchestrate_lock

# 顺序: 盘资源配置(disk.conf，含 CAPACITY_GB)；case 编排分类由 run_tests.sh 的 CASE_REGISTRY 管理
[ -f "${CONF}" ] || { log_err "找不到盘配置文件: ${CONF}"; exit 2; }
# shellcheck disable=SC1090
source "${CONF}"
case "${CAPACITY_GB:-}" in ''|*[!0-9]*) CAPACITY_GB=7680 ;; esac

: "${SERIAL_DISK:=}"
: "${SERIAL_CPU:=}"
: "${SERIAL_IO_THREAD_CPU:=}"
: "${PARALLEL_DISKS:=}"
: "${PARALLEL_CPUS:=}"
: "${PARALLEL_IO_THREAD_CPUS:=}"

[ -n "${SERIAL_DISK}" ] || { log_err "配置缺少 SERIAL_DISK, 请在disk.conf中配置测试使用硬盘"; exit 2; }

# disk.conf 可填系统/sysfs BDF(0000:65:00.0)，此处统一补零为 recordstoreperf 格式(0000:65:00.00)
if declare -f to_perf_bdf >/dev/null 2>&1; then
    SERIAL_DISK="$(to_perf_bdf "${SERIAL_DISK}")"
fi

# 数组化(并行盘同样逐个补零)
declare -a P_DISKS=()
for _d in ${PARALLEL_DISKS}; do
    if declare -f to_perf_bdf >/dev/null 2>&1; then P_DISKS+=("$(to_perf_bdf "${_d}")"); else P_DISKS+=("${_d}"); fi
done
declare -a P_CPUS=(${PARALLEL_CPUS})
declare -a P_IO_CPUS=(${PARALLEL_IO_THREAD_CPUS})
HAS_PARALLEL_DISKS=0
[ "${#P_DISKS[@]}" -gt 0 ] && HAS_PARALLEL_DISKS=1

load_run_tests_list() {   # <mode: baseline|parallel>
    local mode="$1" out rc
    case "${mode}" in
        baseline)
            if [ -n "${QUICK_FLAG}" ]; then
                out=$(bash "${SCRIPT_DIR}/run_tests.sh" --quick --list 2>&1); rc=$?
            else
                out=$(bash "${SCRIPT_DIR}/run_tests.sh" --list 2>&1); rc=$?
            fi
            ;;
        parallel)
            out=$(bash "${SCRIPT_DIR}/run_tests.sh" ${QUICK_FLAG} --list-parallel 2>&1); rc=$?
            ;;
        *) log_err "内部错误: 未知列表模式 ${mode}"; return 2 ;;
    esac
    if [ "${rc}" -ne 0 ]; then
        log_err "读取 run_tests.sh ${mode} case 列表失败(rc=${rc})"
        printf '%s\n' "${out}" | sed 's/^/  /'
        return "${rc}"
    fi
    case "${mode}" in
        baseline) printf '%s\n' "${out}" | sed -n 's/^[[:space:]]*\([0-9][0-9]_[^[:space:]]*\)[[:space:]]*$/\1/p' ;;
        parallel) printf '%s\n' "${out}" | sed -n '/^[[:space:]]*$/d; s/^[[:space:]]*//; s/[[:space:]]*$//; p' ;;
    esac
}

declare -a P_CASES=()
P_CASES_OUT=$(load_run_tests_list parallel) || exit 2
while IFS= read -r _c; do
    [ -n "${_c}" ] && P_CASES+=("${_c}")
done <<< "${P_CASES_OUT}"

hex_digit_value() {
    case "$1" in
        0) echo 0 ;; 1) echo 1 ;; 2) echo 2 ;; 3) echo 3 ;;
        4) echo 4 ;; 5) echo 5 ;; 6) echo 6 ;; 7) echo 7 ;;
        8) echo 8 ;; 9) echo 9 ;; a|A) echo 10 ;; b|B) echo 11 ;;
        c|C) echo 12 ;; d|D) echo 13 ;; e|E) echo 14 ;; f|F) echo 15 ;;
        *) return 1 ;;
    esac
}

cpu_mask_to_cpu_list() {   # <hex-mask>
    local mask="$1" len i ch nibble bit cpu=0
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

cpu_config_key() {   # <hex-mask-or-cpu-id>; 用于重复检查
    local cpu="$1" list count
    case "${cpu}" in
        0x*|0X*)
            list=$(cpu_mask_to_cpu_list "${cpu}" 2>/dev/null | paste -sd ',' -)
            ;;
        ''|*[!0-9]*)
            return 1
            ;;
        *)
            list="${cpu}"
            ;;
    esac
    count=$(printf '%s\n' "${list}" | awk -F',' '{print NF}')
    [ -n "${list}" ] && [ "${count:-0}" -eq 1 ] 2>/dev/null || return 1
    printf 'cpu:%s\n' "${list}"
}

validate_cpu_config() {
    local failed=0 cpu key i j total_disks total_cpus
    declare -a ALL_CPUS=()
    declare -a ALL_CPU_KEYS=()

    if [ -z "${SERIAL_CPU}" ]; then
        log_err "CPU配置错误: SERIAL_CPU 不能为空；要求每盘必须配置一个 CPU"
        failed=1
    else
        key=$(cpu_config_key "${SERIAL_CPU}" 2>/dev/null || true)
        if [ -z "${key}" ]; then
            log_err "CPU配置错误: SERIAL_CPU=${SERIAL_CPU} 无法解析为单个 CPU；可填 CPU id(如 4) 或单 bit mask(如 0x10)"
            failed=1
        else
            ALL_CPUS+=("${SERIAL_CPU}")
            ALL_CPU_KEYS+=("${key}")
        fi
    fi

    if [ "${HAS_PARALLEL_DISKS}" = "1" ]; then
        if [ "${#P_CPUS[@]}" -ne "${#P_DISKS[@]}" ]; then
            log_err "CPU配置错误: PARALLEL_DISKS=${#P_DISKS[@]} 块，但 PARALLEL_CPUS=${#P_CPUS[@]} 个；要求并行盘和CPU一一对应"
            failed=1
        fi
        for ((i=0; i<${#P_DISKS[@]}; i++)); do
            cpu="${P_CPUS[$i]:-}"
            if [ -z "${cpu}" ]; then
                log_err "CPU配置错误: 并行盘 ${P_DISKS[$i]} 未配置对应 CPU"
                failed=1
            else
                key=$(cpu_config_key "${cpu}" 2>/dev/null || true)
                if [ -z "${key}" ]; then
                    log_err "CPU配置错误: 并行盘 ${P_DISKS[$i]} CPU=${cpu} 无法解析为单个 CPU；可填 CPU id(如 4) 或单 bit mask(如 0x10)"
                    failed=1
                else
                    ALL_CPUS+=("${cpu}")
                    ALL_CPU_KEYS+=("${key}")
                fi
            fi
        done
    fi

    total_disks=1
    [ "${HAS_PARALLEL_DISKS}" = "1" ] && total_disks=$((total_disks + ${#P_DISKS[@]}))
    total_cpus=${#ALL_CPUS[@]}
    if [ "${total_cpus}" -ne "${total_disks}" ]; then
        log_err "CPU配置错误: 参测盘 ${total_disks} 块，但有效 CPU ${total_cpus} 个；要求每盘一个 CPU"
        failed=1
    fi

    for ((i=0; i<${#ALL_CPUS[@]}; i++)); do
        for ((j=i+1; j<${#ALL_CPUS[@]}; j++)); do
            if [ "${ALL_CPU_KEYS[$i]}" = "${ALL_CPU_KEYS[$j]}" ]; then
                log_err "CPU配置错误: CPU 重复: ${ALL_CPUS[$i]} / ${ALL_CPUS[$j]}；要求每盘 CPU 不能重复"
                failed=1
            fi
        done
    done

    if [ "${failed}" -ne 0 ]; then
        echo
        echo "当前配置:"
        echo "  SERIAL_DISK=${SERIAL_DISK}"
        echo "  SERIAL_CPU=${SERIAL_CPU:-<空>}"
        echo "  PARALLEL_DISKS=${PARALLEL_DISKS:-<空>}"
        echo "  PARALLEL_CPUS=${PARALLEL_CPUS:-<空>}"
        echo
        echo "要求:"
        echo "  - SERIAL_CPU 必填"
        echo "  - 配置 N 块 PARALLEL_DISKS 时，PARALLEL_CPUS 必须正好 N 个"
        echo "  - 所有 CPU 不能重复"
        return 1
    fi
    return 0
}

if [ "${DRY_RUN}" = "1" ]; then
    validate_cpu_config || exit 2
fi

# 退化: 无并行盘 -> 并行 case 也放到串行盘上顺序跑（1 块盘全部顺序）
if [ "${#P_DISKS[@]}" -eq 0 ]; then
    P_DISKS=("${SERIAL_DISK}")
    P_CPUS=("${SERIAL_CPU}")
    P_IO_CPUS=("${SERIAL_IO_THREAD_CPU:-}")
fi

# ---- 计算串行 case = 默认套件(baseline) 减去编排并行 case ----
declare -a BASELINE=()
BASELINE_OUT=$(load_run_tests_list baseline) || exit 2
while IFS= read -r c; do
    [ -n "${c}" ] && BASELINE+=("${c}")
done <<< "${BASELINE_OUT}"

# 并行集合(空格包裹便于匹配)
PSET=" "
if [ "${#P_CASES[@]}" -gt 0 ]; then
    PSET=" ${P_CASES[*]} "
fi
declare -a SERIAL_CASES=()
for c in "${BASELINE[@]}"; do
    # 跳过属于并行集合的
    [ "${PSET}" != "${PSET/ ${c} / }" ] && continue
    SERIAL_CASES+=("$c")
done

# ---- 并行 case round-robin 预打散到并行盘 ----
NP=${#P_DISKS[@]}
declare -a DISK_QUEUE=()
for ((d=0; d<NP; d++)); do DISK_QUEUE[$d]=""; done
pi=0
if [ "${#P_CASES[@]}" -gt 0 ]; then
    for c in "${P_CASES[@]}"; do
        d=$((pi % NP))
        if [ -z "${DISK_QUEUE[$d]}" ]; then DISK_QUEUE[$d]="$c"; else DISK_QUEUE[$d]="${DISK_QUEUE[$d]} $c"; fi
        pi=$((pi+1))
    done
fi

completed_status() {
    case "$1" in
        FINISHED|PASS) return 0 ;;
        *) return 1 ;;
    esac
}

declare -a SCHED_DEVS=()
declare -a SCHED_CASES=()
append_schedule_cases() {   # <device> <case...>
    local dev="$1" i idx=-1; shift
    [ "$#" -gt 0 ] || return 0
    for ((i=0; i<${#SCHED_DEVS[@]}; i++)); do
        if [ "${SCHED_DEVS[$i]}" = "${dev}" ]; then
            idx=$i
            break
        fi
    done
    if [ "${idx}" -lt 0 ]; then
        SCHED_DEVS+=("${dev}")
        SCHED_CASES+=("$*")
    else
        SCHED_CASES[$idx]="${SCHED_CASES[$idx]} $*"
    fi
}

if [ "${#SERIAL_CASES[@]}" -gt 0 ]; then
    append_schedule_cases "${SERIAL_DISK}" "${SERIAL_CASES[@]}"
fi
for ((d=0; d<NP; d++)); do
    q=(${DISK_QUEUE[$d]})
    [ "${#q[@]}" -gt 0 ] && append_schedule_cases "${P_DISKS[$d]}" "${q[@]}"
done

AUTO_RESUME=0
AUTO_RESUME_REASON=""
detect_partial_previous_run() {
    [ "${DRY_RUN}" = "1" ] && return 0
    [ -n "${RESUME_FLAG}" ] && return 0
    declare -f find_latest_run_dir >/dev/null 2>&1 || return 0

    local prefix total=0 done_count=0 i c s _ latest completed_words
    prefix="run_"
    [ -n "${QUICK_FLAG}" ] && prefix="quick_"

    for ((i=0; i<${#SCHED_DEVS[@]}; i++)); do
        latest=$(find_latest_run_dir "${SCRIPT_DIR}/results/${SCHED_DEVS[$i]}" "${prefix}" || true)
        completed_words=" "
        if [ -n "${latest}" ] && [ -f "${latest}/results.tsv" ]; then
            while IFS=$'\t' read -r c s _; do
                completed_status "${s}" && completed_words="${completed_words}${c} "
            done < "${latest}/results.tsv"
        fi
        for c in ${SCHED_CASES[$i]}; do
            total=$((total + 1))
            [ "${completed_words}" != "${completed_words/ ${c} / }" ] && done_count=$((done_count + 1))
        done
    done

    if [ "${done_count}" -gt 0 ] && [ "${done_count}" -lt "${total}" ]; then
        RESUME_FLAG="--resume"
        AUTO_RESUME=1
        AUTO_RESUME_REASON="检测到同模式上次运行已完成 ${done_count}/${total} 个调度 case，本次自动续测"
    fi
}

detect_partial_previous_run

TS=$(date +%Y%m%d_%H%M%S)
ORCH_DIR="${SCRIPT_DIR}/results/orchestrate_${TS}"
mkdir -p "${ORCH_DIR}"
ORCH_LOG="${ORCH_DIR}/orchestrate.log"
SCHEDULE_FILE="${ORCH_DIR}/schedule.txt"
fail=0

print_schedule() {
    {
        echo "=========================================================="
        echo " 编排计划 (预打散)   配置: ${CONF}"
        echo " 调度文件: ${SCHEDULE_FILE}"
        [ -n "${QUICK_FLAG}" ] && echo " 模式: --quick (每 case 1 组合)"
        [ -n "${RESUME_FLAG}" ] && echo " 模式: --resume (跳过已 FINISHED/PASS 的 case，原地续测)"
        [ "${AUTO_RESUME}" = "1" ] && echo " 续测原因: ${AUTO_RESUME_REASON}"
        [ "${DRY_RUN}" = "1" ] && echo " 模式: --dry-run (只生成命令，不执行/不切驱动)"
        echo "----------------------------------------------------------"
        echo " 阶段一·串行  盘=${SERIAL_DISK}  绑核=${SERIAL_CPU:-无}  IOThread核=${SERIAL_IO_THREAD_CPU:-自动}"
        echo "   串行 case (${#SERIAL_CASES[@]}): ${SERIAL_CASES[*]:-<无>}"
        echo " 阶段二·并行  并行盘 ${NP} 块  (每个 case 只跑一遍，round-robin 打散)"
        for ((d=0; d<NP; d++)); do
            q=(${DISK_QUEUE[$d]})
            echo "   盘${d} ${P_DISKS[$d]}  绑核=${P_CPUS[$d]:-无}  IOThread核=${P_IO_CPUS[$d]:-自动}  (${#q[@]}): ${DISK_QUEUE[$d]:-<无>}"
        done
        echo "=========================================================="
    } | tee "${SCHEDULE_FILE}" | tee -a "${ORCH_LOG}"
}

# ---- 记录“预打散”计划：执行任务前落盘，便于复盘调度结果 ----
print_schedule

if [ "${DRY_RUN}" = "1" ]; then
    log_info "DRY-RUN: 对每块盘执行 run_tests --dry-run，产出各 case 将下发的命令(.cmd)供核对，不实际跑、不切驱动。" | tee -a "${ORCH_LOG}"
fi

# 单盘执行(复用 run_tests.sh)。orchestrate 为 dry-run 时透传 --dry-run:
#   run_tests --dry-run 只打印各 case 命令并落 cases/<case>/*.cmd，不切驱动/不真跑。
#   绑核经 PERF_CPU_MASK 注入 PERF_BIN，命令行/.cmd 里会体现 --perf_cs_IOThreadBindCpuId 与 --core_mask。
#   run_tests 会为每盘每次 run 准备 <run_dir>/workdir/recordstoreperf 并从该目录启动。
run_one_disk() {   # <device> <cpu> <io-thread-cpu> <logfile> <case...>
    local dev="$1" cpu="$2" io_cpu="$3" logf="$4"; shift 4
    local dry=""; [ "${DRY_RUN}" = "1" ] && dry="--dry-run"
    # ${RESUME_FLAG} 使 run_tests 跳过该盘上次已 FINISHED 的 case(--resume 也对显式 case 生效)
    if [ -n "${cpu}" ]; then
        ORCHESTRATE_CHILD=1 PERF_CPU_MASK="${cpu}" PERF_IO_THREAD_CPU="${io_cpu}" bash "${SCRIPT_DIR}/run_tests.sh" ${QUICK_FLAG} ${RESUME_FLAG} ${dry} "${dev}" "$@" > "${logf}" 2>&1
    else
        ORCHESTRATE_CHILD=1 bash "${SCRIPT_DIR}/run_tests.sh" ${QUICK_FLAG} ${RESUME_FLAG} ${dry} "${dev}" "$@" > "${logf}" 2>&1
    fi
}

run_log_noop() {   # <logfile>
    grep -q '没有需要执行的 case' "$1" 2>/dev/null
}

# ---- 阶段一: 串行 ----
if [ "${#SERIAL_CASES[@]}" -gt 0 ]; then
    echo "" | tee -a "${ORCH_LOG}"
    echo ">>> 阶段一·串行: ${#SERIAL_CASES[@]} 个 case @ ${SERIAL_DISK}" | tee -a "${ORCH_LOG}"
    slog="${ORCH_DIR}/serial_${SERIAL_DISK//[:.]/_}.log"
    run_one_disk "${SERIAL_DISK}" "${SERIAL_CPU}" "${SERIAL_IO_THREAD_CPU:-}" "${slog}" "${SERIAL_CASES[@]}"
    src=$?
    if [ "${src}" -eq 0 ]; then
        if run_log_noop "${slog}"; then
            log_ok "串行阶段无需执行（已全部完成） -> ${slog}" | tee -a "${ORCH_LOG}"
        else
            log_ok "串行阶段完成 -> ${slog}" | tee -a "${ORCH_LOG}"
        fi
    else
        log_err "串行阶段有失败(rc=${src}) -> ${slog}" | tee -a "${ORCH_LOG}"; fail=1
    fi
else
    log_info "无串行 case，跳过阶段一" | tee -a "${ORCH_LOG}"
fi

# ---- 阶段二: 并行 ----
# 真跑: 各盘后台并发 + wait；DRY-RUN: 逐盘顺序执行(仅打印命令)，输出更清晰。
if [ "${#P_CASES[@]}" -gt 0 ]; then
    echo "" | tee -a "${ORCH_LOG}"
    echo ">>> 阶段二·并行: ${#P_CASES[@]} 个 case 打散到 ${NP} 盘" | tee -a "${ORCH_LOG}"
    if [ "${DRY_RUN}" = "1" ]; then
        for ((d=0; d<NP; d++)); do
            [ -z "${DISK_QUEUE[$d]}" ] && continue
            plog="${ORCH_DIR}/parallel_${P_DISKS[$d]//[:.]/_}.log"
            echo "   [DRY-RUN] ${P_DISKS[$d]} 绑核=${P_CPUS[$d]:-无} IOThread核=${P_IO_CPUS[$d]:-自动} -> ${plog}" | tee -a "${ORCH_LOG}"
            run_one_disk "${P_DISKS[$d]}" "${P_CPUS[$d]:-}" "${P_IO_CPUS[$d]:-}" "${plog}" ${DISK_QUEUE[$d]}
            if run_log_noop "${plog}"; then
                echo "   [SKIP] ${P_DISKS[$d]} 无需执行（已全部完成） -> ${plog}" | tee -a "${ORCH_LOG}"
            fi
        done
    else
        declare -a PIDS=() PLOGS=() PDEVS=()
        for ((d=0; d<NP; d++)); do
            [ -z "${DISK_QUEUE[$d]}" ] && continue
            plog="${ORCH_DIR}/parallel_${P_DISKS[$d]//[:.]/_}.log"
            run_one_disk "${P_DISKS[$d]}" "${P_CPUS[$d]:-}" "${P_IO_CPUS[$d]:-}" "${plog}" ${DISK_QUEUE[$d]} &
            PIDS+=($!); PLOGS+=("${plog}"); PDEVS+=("${P_DISKS[$d]}")
            echo "   [启动] ${P_DISKS[$d]} PID=$! 绑核=${P_CPUS[$d]:-无} IOThread核=${P_IO_CPUS[$d]:-自动} -> ${plog}" | tee -a "${ORCH_LOG}"
        done
        for i in "${!PIDS[@]}"; do
            wait "${PIDS[$i]}"; rc=$?
            if [ "${rc}" -eq 0 ]; then
                if run_log_noop "${PLOGS[$i]}"; then
                    echo " [SKIP] ${PDEVS[$i]} 无需执行（已全部完成） -> ${PLOGS[$i]}" | tee -a "${ORCH_LOG}"
                else
                    echo " [FINISHED] ${PDEVS[$i]}" | tee -a "${ORCH_LOG}"
                fi
            else
                echo " [FAIL] ${PDEVS[$i]} (rc=${rc}) -> ${PLOGS[$i]}" | tee -a "${ORCH_LOG}"; fail=1
            fi
        done
    fi
else
    log_info "无并行 case，跳过阶段二" | tee -a "${ORCH_LOG}"
fi

echo "" | tee -a "${ORCH_LOG}"
echo "==========================================================" | tee -a "${ORCH_LOG}"
if [ "${DRY_RUN}" = "1" ]; then
    echo " DRY-RUN 预演完成  编排日志: ${ORCH_DIR}" | tee -a "${ORCH_LOG}"
    echo " 各盘将下发的命令(逐 case 核对): results/<device>/<dryrun_run_|dryrun_quick_>*/cases/<case>/*.cmd" | tee -a "${ORCH_LOG}"
    echo " 各盘完整命令流水: ${ORCH_DIR}/serial_*.log 、 ${ORCH_DIR}/parallel_*.log" | tee -a "${ORCH_LOG}"
    echo "==========================================================" | tee -a "${ORCH_LOG}"
    log_ok "DRY-RUN 完成（未实际执行；如需清理预演产物: ./clean_results.sh）"
    exit 0
fi
echo " 编排完成  日志目录: ${ORCH_DIR}" | tee -a "${ORCH_LOG}"
echo " 各盘详细结果: results/<device>/run_*/(或 quick_*)" | tee -a "${ORCH_LOG}"
echo "==========================================================" | tee -a "${ORCH_LOG}"

[ "${fail}" -eq 0 ] && { log_ok "全部测试完成"; exit 0; } || { log_err "存在失败，见上方日志"; exit 1; }
