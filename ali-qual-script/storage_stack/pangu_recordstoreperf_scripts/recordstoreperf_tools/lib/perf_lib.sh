#!/bin/bash
# =============================================================================
# lib/perf_lib.sh —— 可复用通用函数库
# -----------------------------------------------------------------------------
# 只定义函数、不执行任何动作，可被 case 脚本(_common.sh)与 driver 脚本安全 source，
# 在 set -e / set -u 下均不产生副作用。
# =============================================================================

# ---------- 颜色 / 日志 ----------
# 仅当 stdout 为终端时上色，重定向到文件时不写入转义序列
if [ -t 1 ]; then
    _C_RED=$'\033[31m'; _C_GRN=$'\033[32m'; _C_YEL=$'\033[33m'; _C_BLU=$'\033[34m'; _C_RST=$'\033[0m'
else
    _C_RED=''; _C_GRN=''; _C_YEL=''; _C_BLU=''; _C_RST=''
fi

log_info() { echo "${_C_BLU}[INFO]${_C_RST} $*"; }
log_ok()   { echo "${_C_GRN}[ OK ]${_C_RST} $*"; }
log_warn() { echo "${_C_YEL}[WARN]${_C_RST} $*"; }
log_err()  { echo "${_C_RED}[FAIL]${_C_RST} $*"; }

# ---------- 数值换算 ----------
# round_mul <int> <ratio> -> 四舍五入的整数 (int * ratio)
round_mul() {
    awk -v a="$1" -v b="$2" 'BEGIN { printf "%.0f", a * b }'
}

# round_mul_100 <int> <ratio> -> (int * ratio) 按最近整百取整
# 用于把"可用容量 × 水位比例"换算成整百 GB 的 datasize（不出现零头/小数）
round_mul_100() {
    awk -v a="$1" -v b="$2" 'BEGIN { printf "%d", int((a * b) / 100 + 0.5) * 100 }'
}

# ---------- BDF 归一化 ----------
# to_perf_bdf <bdf> -> recordstoreperf 格式(末尾补一位 0)
#   接受系统/sysfs 格式 0000:65:00.0 -> 0000:65:00.00；已是 .NN(两位) 则原样返回。
#   与 prepare_device_format 的反向转换(sed 's/\.\([0-9]\)[0-9]$/.\1/')一致。
to_perf_bdf() {
    case "$1" in
        *.[0-9][0-9]) printf '%s'  "$1" ;;   # 已是 recordstoreperf 格式
        *.[0-9])      printf '%s0' "$1" ;;    # sysfs 格式，补一个 0
        *)            printf '%s'  "$1" ;;    # 非常规，原样
    esac
}

# ---------- 结果目录辅助 ----------
# find_latest_run_dir <results/<dev> 基础目录> [前缀=run_] -> 最近一次含 results.tsv 的运行目录
# 只认带 results.tsv 的真实目录，跳过 dry-run 等产生的空目录与 latest/quick_latest 软链
# 前缀用于区分正式(run_)与快速(quick_)运行，使 --resume/--rerun-failed 只匹配同模式的历史运行
# 用管道而非进程替换 <(...)，以便在 bash --posix / sh 下 source 也不报语法错误
find_latest_run_dir() {
    local base="$1" prefix="${2:-run_}"
    ls -1dt "${base}/${prefix}"* 2>/dev/null | while IFS= read -r d; do
        [ -L "${d}" ] && continue
        [ -d "${d}" ] || continue
        if [ -f "${d}/results.tsv" ]; then
            echo "${d}"
            break
        fi
    done
}

# ---------- 运行中 PID 记录 ----------
# 追加式记录运行中的 driver / recordstoreperf 进程，供 run_orchestrate.sh --stop 精准停止。
# 格式:
#   time<TAB>START|END<TAB>pid<TAB>ppid<TAB>role<TAB>device<TAB>result_dir<TAB>case<TAB>cmd
perf_pid_registry_file() {   # <repo-root>
    local root="$1"
    printf '%s/results/.running_pids.tsv\n' "${root}"
}

perf_pid_registry_append() {
    local registry="$1" event="$2" pid="$3" ppid="$4" role="$5" device="$6" result_dir="$7" case_name="$8"
    shift 8
    [ -n "${registry}" ] || return 0
    mkdir -p "$(dirname "${registry}")" 2>/dev/null || true
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$(date '+%F %T')" "${event}" "${pid}" "${ppid}" "${role}" "${device}" "${result_dir}" "${case_name}" "$*" \
        >> "${registry}" 2>/dev/null || true
}

perf_pid_registry_start() {
    perf_pid_registry_append "$1" "START" "$2" "$3" "$4" "$5" "$6" "$7" "$8"
}

perf_pid_registry_end() {
    perf_pid_registry_append "$1" "END" "$2" "$3" "$4" "$5" "$6" "$7" "$8"
}
