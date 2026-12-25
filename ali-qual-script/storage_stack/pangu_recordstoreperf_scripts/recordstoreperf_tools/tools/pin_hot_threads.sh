#!/usr/bin/env bash
# =============================================================================
# pin_hot_threads.sh —— 监控 recordstoreperf 热线程，并按目标 CPU 重新绑定。
#
# 用法:
#   # 兼容旧用法: 监控指定进程名，把热线程绑到单个目标核
#   sudo ./tools/pin_hot_threads.sh [目标核] [进程名] [间隔s] [CPU阈值%]
#   sudo ./tools/pin_hot_threads.sh 12 recordstoreperf 5 80
#
#   # 新用法: 从 config/disk.conf 读取参测盘与 CPU 配置，对每块盘独立纠偏
#   sudo ./tools/pin_hot_threads.sh --disk-conf
#   sudo ./tools/pin_hot_threads.sh --disk-conf -c config/disk.conf -i 5 -s 5 -t 80
#
# 说明:
#   - 只处理 CPU 占用超过阈值的线程，避免把低负载辅助线程全部绑死。
#   - disk-conf 模式按命令行中的 BDF 匹配 recordstoreperf 进程，支持 sysfs BDF
#     (0000:65:00.0) 与 recordstoreperf BDF (0000:65:00.00)。
#   - recordstoreperf 命令行参数可使用 CPU id；taskset 纠偏时内部会转换为 mask。
# =============================================================================

if [ -z "${_PIN_HOT_THREADS_REEXEC:-}" ]; then
    _PIN_HOT_THREADS_REEXEC=1 exec bash "$0" "$@"
fi

set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

MODE=single
TARGET_CORE=${1:-12}
PROC_NAME=${2:-recordstoreperf}
INTERVAL=${3:-5}
CPU_THRESHOLD=${4:-50}
SAMPLE=5
CONF="${ROOT_DIR}/config/disk.conf"
LOG_FILE="pin_thread_$(date +%Y%m%d_%H%M%S).log"
SELF=$$
CLK_TCK=$(getconf CLK_TCK 2>/dev/null || echo 100)
MAX_CPU_ID=255
PID_REGISTRY="${ROOT_DIR}/results/.running_pids.tsv"

usage() {
    awk 'NR >= 2 { if ($0 !~ /^#/) exit; sub(/^# ?/, ""); print }' "$0"
    exit "${1:-0}"
}

need_val() {
    [ $# -ge 2 ] || { echo "错误: 选项 $1 需要一个参数" >&2; exit 2; }
}

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $1" | tee -a "$LOG_FILE"
}

trim_spaces() {
    local v="$1"
    v="${v#"${v%%[![:space:]]*}"}"
    v="${v%"${v##*[![:space:]]}"}"
    printf '%s\n' "$v"
}

to_perf_bdf_local() {
    local bdf="$1"
    case "$bdf" in
        *.[0-9a-fA-F][0-9a-fA-F]) printf '%s\n' "$bdf" ;;
        *.[0-9a-fA-F]) printf '%s0\n' "$bdf" ;;
        *) printf '%s\n' "$bdf" ;;
    esac
}

to_sysfs_bdf_local() {
    local bdf="$1"
    case "$bdf" in
        *.[0-9a-fA-F][0-9a-fA-F]) printf '%s\n' "${bdf%?}" ;;
        *) printf '%s\n' "$bdf" ;;
    esac
}

hex_digit_bits() {
    case "$1" in
        0) echo "" ;;
        1) echo "0" ;;
        2) echo "1" ;;
        3) echo "0 1" ;;
        4) echo "2" ;;
        5) echo "0 2" ;;
        6) echo "1 2" ;;
        7) echo "0 1 2" ;;
        8) echo "3" ;;
        9) echo "0 3" ;;
        a|A) echo "1 3" ;;
        b|B) echo "0 1 3" ;;
        c|C) echo "2 3" ;;
        d|D) echo "0 2 3" ;;
        e|E) echo "1 2 3" ;;
        f|F) echo "0 1 2 3" ;;
        *) return 1 ;;
    esac
}

cpu_to_hex_digit() {
    case "$1" in
        0) echo 1 ;; 1) echo 2 ;; 2) echo 4 ;; 3) echo 8 ;;
        *) return 1 ;;
    esac
}

normalize_cpu_mask() {
    local mask="$1" body
    case "$mask" in
        0x*) body=${mask#0x} ;;
        0X*) body=${mask#0X} ;;
        *) printf '%s\n' "$mask"; return 0 ;;
    esac
    case "$body" in
        ''|*[!0-9a-fA-F]*) return 1 ;;
    esac
    body=$(printf '%s' "$body" | tr 'A-F' 'a-f' | sed 's/^0*//')
    printf '0x%s\n' "${body:-0}"
}

bind_cpu_spec_to_mask() {  # <hex-mask-or-cpu-id>; recordstoreperf 新参数是 CPU id
    local spec="$1"
    case "$spec" in
        0x*|0X*) normalize_cpu_mask "$spec" ;;
        ''|*[!0-9]*) return 1 ;;
        *) cpu_to_mask "$spec" ;;
    esac
}

mask_to_cpulist() {  # <hex-mask>; 查表解析，支持 CPU 0-255
    local mask="$1" body len pos digit bits bit cpu
    local cpus=()

    mask=$(normalize_cpu_mask "$mask") || return 1
    case "$mask" in
        0x*) body=${mask#0x} ;;
        *) return 1 ;;
    esac
    [ "$body" = "0" ] && { echo ""; return 0; }

    len=${#body}
    [ "$len" -le 64 ] || return 1
    for ((pos = 0; pos < len; pos++)); do
        digit=${body:$((len - 1 - pos)):1}
        bits=$(hex_digit_bits "$digit") || return 1
        for bit in $bits; do
            cpu=$((pos * 4 + bit))
            [ "$cpu" -le "$MAX_CPU_ID" ] || return 1
            cpus+=("$cpu")
        done
    done

    (IFS=,; printf '%s\n' "${cpus[*]}")
}

cpu_to_mask() {  # <cpu-id>; 查表生成，支持 CPU 0-255
    local cpu="$1" nibble bit digit zeros="" i
    [[ "$cpu" =~ ^[0-9]+$ ]] || return 1
    [ "$cpu" -le "$MAX_CPU_ID" ] || return 1

    nibble=$((cpu / 4))
    bit=$((cpu % 4))
    digit=$(cpu_to_hex_digit "$bit") || return 1
    for ((i = 0; i < nibble; i++)); do
        zeros="${zeros}0"
    done
    printf '0x%s%s\n' "$digit" "$zeros"
}

normalize_cpulist() {  # <list>; 展开 1,3 / 1-3，便于比较
    local list="$1" part start end cpu
    local cpus=()
    local IFS=','

    for part in $list; do
        part="${part//[[:space:]]/}"
        [ -z "$part" ] && continue
        if [[ "$part" == *-* ]]; then
            start=${part%%-*}
            end=${part##*-}
            [[ "$start" =~ ^[0-9]+$ && "$end" =~ ^[0-9]+$ ]] || return 1
            [ "$start" -le "$end" ] || return 1
            [ "$end" -le "$MAX_CPU_ID" ] || return 1
            for ((cpu = start; cpu <= end; cpu++)); do
                cpus+=("$cpu")
            done
        else
            [[ "$part" =~ ^[0-9]+$ ]] || return 1
            [ "$part" -le "$MAX_CPU_ID" ] || return 1
            cpus+=("$part")
        fi
    done

    (IFS=,; printf '%s\n' "${cpus[*]}")
}

core_in_cpulist() {  # <core> <normalized-list>
    local core="$1" list="$2" item
    IFS=',' read -r -a _cpus <<< "$list"
    for item in "${_cpus[@]}"; do
        [ "$item" = "$core" ] && return 0
    done
    return 1
}

target_desc() {
    local mask="$1" list
    list=$(mask_to_cpulist "$mask" || true)
    if [ -n "$list" ]; then
        printf '%s(CPU %s)' "$mask" "$list"
    else
        printf '%s' "$mask"
    fi
}

read_allowed_list() {  # <tid-status-path>
    awk -F: '/Cpus_allowed_list/{gsub(/^[ \t]+/,"",$2); print $2; exit}' "$1" 2>/dev/null
}

# 从 /proc/.../stat 取 "jiffies processor"：jiffies=utime+stime，processor=当前所在核
# comm 字段带括号且可能含空格/括号，用 ##*) 去到最后一个 ") " 之后再切字段。
stat_fields() {  # <stat-path>; 成功 echo "<jiffies> <core>"
    local raw rest
    [ -r "$1" ] || return 1
    raw=$(<"$1") || return 1
    [ -n "$raw" ] || return 1
    rest=${raw##*) }
    set -- $rest
    [ $# -ge 37 ] || return 1
    echo "$(( ${12} + ${13} )) ${37}"
}

taskset_pin_tid() {  # <tid> <target-mask>
    local tid="$1" mask="$2"
    taskset -p "$mask" "$tid" >/dev/null 2>&1
}

sample_and_pin_pid() {  # <pid> <target-mask> <label>
    local pid="$1" mask="$2" label="$3" tdir tid sp f j1 j0 dj pct core allow target_list allow_norm key
    tdir="/proc/$pid/task"
    [ -d "$tdir" ] || return 0

    declare -A J0=()
    for sp in "$tdir"/*/stat; do
        [ -r "$sp" ] || continue
        tid=$(basename "$(dirname "$sp")")
        f=$(stat_fields "$sp") || continue
        J0["$tid"]=${f%% *}
    done

    sleep "$SAMPLE"

    target_list=$(mask_to_cpulist "$mask" || true)
    target_list=$(normalize_cpulist "$target_list" 2>/dev/null || printf '%s\n' "$target_list")

    for sp in "$tdir"/*/stat; do
        [ -r "$sp" ] || continue
        tid=$(basename "$(dirname "$sp")")
        f=$(stat_fields "$sp") || continue
        j1=${f%% *}
        core=${f##* }
        j0=${J0["$tid"]:-}
        [ -z "$j0" ] && continue
        dj=$(( j1 - j0 ))
        [ "$dj" -lt 0 ] && continue
        pct=$(( dj * 100 / (CLK_TCK * SAMPLE) ))
        [ "$pct" -lt "$CPU_THRESHOLD" ] && continue

        allow=$(read_allowed_list "/proc/$pid/task/$tid/status")
        allow_norm=$(normalize_cpulist "$allow" 2>/dev/null || printf '%s\n' "$allow")

        # 参数绑核失效时，可能线程当前刚好在目标核上，但 allowed 仍是 0-N；
        # 这种场景也要收窄 allowed，防止后续迁移。
        if [ -n "$target_list" ] && [ "$allow_norm" = "$target_list" ] && core_in_cpulist "$core" "$target_list"; then
            continue
        fi

        if taskset_pin_tid "$tid" "$mask"; then
            key="${tid}:${mask}"
            if [ "${PIN_LOGGED[$key]:-0}" != "1" ]; then
                log "[PIN] ${label} PID=$pid TID=$tid CPU=${pct}% core=${core} allowed=${allow:-?} -> $(target_desc "$mask")"
                PIN_LOGGED["$key"]=1
            else
                log "[PIN] ${label} PID=$pid TID=$tid CPU=${pct}% core=${core} -> $(target_desc "$mask")"
            fi
        else
            log "[FAIL] ${label} PID=$pid TID=$tid taskset 失败(权限/CPU mask 不合法?): $(target_desc "$mask")"
        fi
    done
    unset J0
}

recordstoreperf_pid_matches_disk() {  # <pid> <sysfs-bdf> <perf-bdf>
    local pid="$1" sysfs_bdf="$2" perf_bdf="$3" comm cmd
    [ -r "/proc/$pid/comm" ] || return 1
    [ -r "/proc/$pid/cmdline" ] || return 1
    comm=$(tr -d '\0' 2>/dev/null < "/proc/$pid/comm" || true)
    [ "$comm" = "recordstoreperf" ] || return 1
    cmd=$(tr '\0' ' ' 2>/dev/null < "/proc/$pid/cmdline" || true)
    [ -n "$cmd" ] || return 1
    case "$cmd" in
        *" $perf_bdf "*|*" $perf_bdf"|*" $sysfs_bdf "*|*" $sysfs_bdf") return 0 ;;
        *) return 1 ;;
    esac
}

find_disk_pids() {  # <sysfs-bdf> <perf-bdf>
    local sysfs_bdf="$1" perf_bdf="$2" pid
    for p in /proc/[0-9]*; do
        pid=${p##*/}
        [ "$pid" = "$SELF" ] && continue
        recordstoreperf_pid_matches_disk "$pid" "$sysfs_bdf" "$perf_bdf" && printf '%s\n' "$pid"
    done
}

pid_cmdline() {
    [ -r "/proc/$1/cmdline" ] || return 0
    tr '\0' ' ' 2>/dev/null < "/proc/$1/cmdline" || true
}

pid_bind_mask() {  # <pid>; echo normalized mask if command line contains --perf_cs_IOThreadBindCpuId
    local pid="$1" cmd token val
    cmd=$(pid_cmdline "$pid")
    for token in $cmd; do
        case "$token" in
            --perf_cs_IOThreadBindCpuId=*)
                val=${token#--perf_cs_IOThreadBindCpuId=}
                bind_cpu_spec_to_mask "$val" 2>/dev/null && return 0
                ;;
        esac
    done
    return 1
}

pid_env_value() {  # <pid> <name>
    local pid="$1" name="$2" kv
    [ -r "/proc/$pid/environ" ] || return 1
    while IFS= read -r kv; do
        case "$kv" in
            "${name}="*) printf '%s\n' "${kv#*=}"; return 0 ;;
        esac
    done < <(tr '\0' '\n' 2>/dev/null < "/proc/$pid/environ")
    return 1
}

pid_ppid() {  # <pid>
    awk '/^PPid:/{print $2; exit}' "/proc/$1/status" 2>/dev/null
}

pid_or_ancestor_perf_cpu_mask() {  # <pid>; echo normalized PERF_CPU_MASK from pid/ancestor env
    local pid="$1" p val depth=0
    p="$pid"
    while [ -n "$p" ] && [ "$p" != "0" ] && [ "$depth" -lt 16 ]; do
        val=$(pid_env_value "$p" PERF_CPU_MASK || true)
        if [ -n "$val" ]; then
            normalize_cpu_mask "$val" 2>/dev/null && return 0
        fi
        p=$(pid_ppid "$p")
        depth=$((depth + 1))
    done
    return 1
}

pid_ancestor_list() {  # <pid>; echo pid and ancestors, one per line
    local p="$1" depth=0
    while [ -n "$p" ] && [ "$p" != "0" ] && [ "$depth" -lt 16 ]; do
        printf '%s\n' "$p"
        p=$(pid_ppid "$p")
        depth=$((depth + 1))
    done
}

registry_case_for_pid() {  # <pid>; echo running case from pid registry if found
    local pid="$1" ids
    [ -r "$PID_REGISTRY" ] || return 1
    ids=$(pid_ancestor_list "$pid" | paste -sd '|' -)
    [ -n "$ids" ] || return 1
    awk -F '\t' -v ids="^("ids")$" '
        $3 ~ ids && $5 == "recordstoreperf" && $8 != "-" {
            if ($2 == "START") {
                running[$3] = $8
            } else if ($2 == "END") {
                delete running[$3]
            }
        }
        END {
            for (pid in running) {
                print running[pid]
                exit
            }
        }
    ' "$PID_REGISTRY"
}

load_parallel_case_set() {
    local c
    declare -g -A PARALLEL_CASE_SET=()
    if [ -x "${ROOT_DIR}/run_tests.sh" ]; then
        while IFS= read -r c; do
            [ -n "$c" ] && PARALLEL_CASE_SET["$c"]=1
        done < <(bash "${ROOT_DIR}/run_tests.sh" --list-parallel 2>/dev/null)
    fi
}

case_is_parallel() {  # <case-name>
    [ "${PARALLEL_CASE_SET[$1]:-0}" = "1" ]
}

mask_for_disk_case_phase() {  # <perf-bdf> <case-name>; echo expected mask
    local perf_bdf="$1" case_name="$2" i d
    if case_is_parallel "$case_name"; then
        for ((i=0; i<${#PARALLEL_TARGET_DISKS[@]}; i++)); do
            d=$(to_perf_bdf_local "${PARALLEL_TARGET_DISKS[$i]}")
            if [ "$d" = "$perf_bdf" ]; then
                normalize_cpu_mask "${PARALLEL_TARGET_MASKS[$i]}" 2>/dev/null && return 0
            fi
        done
    else
        if [ -n "${SERIAL_TARGET_DISK:-}" ] && [ "$(to_perf_bdf_local "$SERIAL_TARGET_DISK")" = "$perf_bdf" ]; then
            normalize_cpu_mask "${SERIAL_TARGET_MASK:-}" 2>/dev/null && return 0
        fi
    fi
    return 1
}

disk_mapping_count() {  # <perf-bdf>
    local perf_bdf="$1" i d count=0
    for ((i=0; i<${#TARGET_DISKS[@]}; i++)); do
        d=$(to_perf_bdf_local "${TARGET_DISKS[$i]}")
        [ "$d" = "$perf_bdf" ] && count=$((count + 1))
    done
    printf '%s\n' "$count"
}

load_disk_conf_targets() {
    [ -f "$CONF" ] || { echo "错误: 找不到配置文件: $CONF" >&2; exit 2; }
    # shellcheck disable=SC1090
    source "$CONF"
    : "${SERIAL_DISK:=}"
    : "${SERIAL_CPU:=}"
    : "${PARALLEL_DISKS:=}"
    : "${PARALLEL_CPUS:=}"

    declare -g -a TARGET_DISKS=()
    declare -g -a TARGET_MASKS=()
    declare -g -a TARGET_LABELS=()
    declare -g -a PARALLEL_TARGET_DISKS=()
    declare -g -a PARALLEL_TARGET_MASKS=()
    declare -g SERIAL_TARGET_DISK=""
    declare -g SERIAL_TARGET_MASK=""

    local disks=() cpus=() i target_mask

    if [ -n "$SERIAL_DISK" ] && [ -n "$SERIAL_CPU" ]; then
        target_mask=$(bind_cpu_spec_to_mask "$SERIAL_CPU" 2>/dev/null || true)
        [ -n "$target_mask" ] || { echo "错误: SERIAL_CPU=${SERIAL_CPU} 无法解析为 CPU id 或单 bit mask" >&2; exit 2; }
        SERIAL_TARGET_DISK="$SERIAL_DISK"
        SERIAL_TARGET_MASK="$target_mask"
        TARGET_DISKS+=("$SERIAL_DISK")
        TARGET_MASKS+=("$target_mask")
        TARGET_LABELS+=("串行盘")
    fi

    read -r -a disks <<< "$PARALLEL_DISKS"
    read -r -a cpus <<< "$PARALLEL_CPUS"
    if [ "${#disks[@]}" -ne "${#cpus[@]}" ]; then
        echo "错误: PARALLEL_DISKS=${#disks[@]} 块，但 PARALLEL_CPUS=${#cpus[@]} 个，无法一一对应" >&2
        exit 2
    fi
    for ((i=0; i<${#disks[@]}; i++)); do
        [ -z "${disks[$i]}" ] && continue
        target_mask=$(bind_cpu_spec_to_mask "${cpus[$i]}" 2>/dev/null || true)
        [ -n "$target_mask" ] || { echo "错误: PARALLEL_CPUS[$((i + 1))]=${cpus[$i]} 无法解析为 CPU id 或单 bit mask" >&2; exit 2; }
        PARALLEL_TARGET_DISKS+=("${disks[$i]}")
        PARALLEL_TARGET_MASKS+=("$target_mask")
        TARGET_DISKS+=("${disks[$i]}")
        TARGET_MASKS+=("$target_mask")
        TARGET_LABELS+=("并行盘$((i + 1))")
    done

    [ "${#TARGET_DISKS[@]}" -gt 0 ] || { echo "错误: disk.conf 未配置 SERIAL_DISK/PARALLEL_DISKS" >&2; exit 2; }
    load_parallel_case_set
}

run_disk_conf_mode() {
    local i raw_disk sysfs_bdf perf_bdf mask label pids pid found_any dup_count bind_mask case_name phase_mask norm_mask warn_key

    load_disk_conf_targets

    log "开始监控 disk.conf: conf=$CONF 间隔=${INTERVAL}s 采样=${SAMPLE}s 阈值=${CPU_THRESHOLD}% (CLK_TCK=$CLK_TCK)"
    for ((i=0; i<${#TARGET_DISKS[@]}; i++)); do
        log "  ${TARGET_LABELS[$i]} disk=${TARGET_DISKS[$i]} -> $(target_desc "${TARGET_MASKS[$i]}")"
    done

    while true; do
        found_any=0
        for ((i=0; i<${#TARGET_DISKS[@]}; i++)); do
            raw_disk="${TARGET_DISKS[$i]}"
            mask="${TARGET_MASKS[$i]}"
            label="${TARGET_LABELS[$i]}"
            sysfs_bdf=$(to_sysfs_bdf_local "$raw_disk")
            perf_bdf=$(to_perf_bdf_local "$raw_disk")
            dup_count=$(disk_mapping_count "$perf_bdf")

            pids=$(find_disk_pids "$sysfs_bdf" "$perf_bdf")
            if [ -z "$pids" ]; then
                continue
            fi
            found_any=1
            for pid in $pids; do
                if [ "$dup_count" -gt 1 ]; then
                    bind_mask=$(pid_bind_mask "$pid" || true)
                    [ -z "$bind_mask" ] && bind_mask=$(pid_or_ancestor_perf_cpu_mask "$pid" || true)
                    if [ -n "$bind_mask" ]; then
                        if [ "$(normalize_cpu_mask "$mask")" != "$bind_mask" ]; then
                            continue
                        fi
                    else
                        # 串行/并行不会同时跑同一盘。若进程/父进程没有暴露 PERF_CPU_MASK，
                        # 从运行中 PID 登记里取当前 case，再按 case 阶段选择该盘本轮 CPU。
                        case_name=$(registry_case_for_pid "$pid" || true)
                        phase_mask=""
                        [ -n "$case_name" ] && phase_mask=$(mask_for_disk_case_phase "$perf_bdf" "$case_name" || true)
                        norm_mask=$(normalize_cpu_mask "$mask")
                        if [ -n "$phase_mask" ]; then
                            if [ "$norm_mask" != "$phase_mask" ]; then
                                continue
                            fi
                        else
                            warn_key="${pid}:${perf_bdf}:no_phase_mask"
                            if [ "${PIN_LOGGED[$warn_key]:-0}" != "1" ]; then
                                log "[WARN] ${label}/${perf_bdf} 同盘存在多个 CPU 配置，PID=$pid 无法识别本轮 CPU(case=${case_name:-未知})，跳过以避免绑错"
                                PIN_LOGGED[$warn_key]=1
                            fi
                            continue
                        fi
                    fi
                fi
                sample_and_pin_pid "$pid" "$mask" "${label}/${perf_bdf}"
            done
        done

        [ "$found_any" = "0" ] && log "[INFO] 未发现 disk.conf 中参测盘对应的 recordstoreperf 进程"
        sleep "$INTERVAL"
    done
}

run_single_mode() {
    local mask pids pid

    [[ "$TARGET_CORE" =~ ^[0-9]+$ ]] || { echo "错误: 目标核需为非负整数" >&2; exit 2; }
    mask=$(cpu_to_mask "$TARGET_CORE" || true)
    [ -n "$mask" ] || { echo "错误: 无法把 CPU ${TARGET_CORE} 转换为 mask" >&2; exit 2; }

    log "开始监控: 目标核=$TARGET_CORE mask=$mask 进程=$PROC_NAME 间隔=${INTERVAL}s 采样=${SAMPLE}s 阈值=${CPU_THRESHOLD}% (CLK_TCK=$CLK_TCK)"
    while true; do
        pids=$(pgrep -f "$PROC_NAME" 2>/dev/null | grep -vx "$SELF" | head -10)
        for pid in $pids; do
            sample_and_pin_pid "$pid" "$mask" "$PROC_NAME"
        done
        sleep "$INTERVAL"
    done
}

while [ $# -gt 0 ]; do
    case "$1" in
        --disk-conf|--from-disk-conf)
            MODE=disk_conf
            shift
            ;;
        -c|--conf)
            need_val "$@"
            CONF="$2"
            shift 2
            ;;
        -i|--interval)
            need_val "$@"
            INTERVAL="$2"
            shift 2
            ;;
        -s|--sample)
            need_val "$@"
            SAMPLE="$2"
            shift 2
            ;;
        -t|--threshold)
            need_val "$@"
            CPU_THRESHOLD="$2"
            shift 2
            ;;
        -l|--log)
            need_val "$@"
            LOG_FILE="$2"
            shift 2
            ;;
        -h|--help)
            usage 0
            ;;
        --)
            shift
            break
            ;;
        *)
            break
            ;;
    esac
done

declare -A PIN_LOGGED=()

command -v taskset >/dev/null 2>&1 || { echo "错误: 缺少 taskset(util-linux)" >&2; exit 1; }
[ -d /proc ] || { echo "错误: 无 /proc，本脚本仅支持 Linux" >&2; exit 1; }
[[ "$INTERVAL" =~ ^[0-9]+$ ]] || { echo "错误: interval 必须是非负整数" >&2; exit 2; }
[[ "$SAMPLE" =~ ^[0-9]+$ ]] || { echo "错误: sample 必须是非负整数" >&2; exit 2; }
[[ "$CPU_THRESHOLD" =~ ^[0-9]+$ ]] || { echo "错误: threshold 必须是非负整数" >&2; exit 2; }
[ "$SAMPLE" -gt 0 ] || { echo "错误: sample 必须大于 0" >&2; exit 2; }
[ "$(id -u)" -eq 0 ] || log "[WARN] 非 root 运行，绑定他人线程可能报 EPERM"

case "$MODE" in
    disk_conf) run_disk_conf_mode ;;
    single)    run_single_mode ;;
    *)         echo "内部错误: 未知模式 $MODE" >&2; exit 2 ;;
esac
