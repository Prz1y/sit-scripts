#!/bin/bash
# =============================================================================
# clean_results.sh —— 一键清理测试产生的日志/结果文件（results/ 目录）
# -----------------------------------------------------------------------------
# 清理对象: results/ 下的全部运行产物
#   - 单盘: results/<dev>/<ts>/ , results/<dev>/master_<ts>/ , .../latest 软链
#   - 快速: results/<dev>/quick_master_<ts>/
#   - 多盘: results/parallel_<ts>/
#   （即各 case 的 *.log / *.csv、run 级 workdir、combo_results.tsv / results.tsv / summary.txt / driver.log）
#
# 用法:
#   ./clean_results.sh                 # 清理全部 results/ 产物（交互确认）
#   ./clean_results.sh <deviceId>      # 仅清理指定设备的产物
#   ./clean_results.sh --dry-run       # 只列出将删除的内容，不实际删除
#   ./clean_results.sh -y              # 跳过确认直接删除
#   ./clean_results.sh --keep N        # 每个设备/parallel 仅保留最近 N 次运行
#   ./clean_results.sh <dev> --keep 3 -y
# =============================================================================

# 依赖 bash；被 sh / bash --posix 调起时自动改用 bash 重跑
if [ -z "${BASH_VERSION:-}" ] || shopt -qo posix 2>/dev/null; then
    exec bash "$0" "$@"
fi

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "${SCRIPT_DIR}/lib/perf_lib.sh" ] && source "${SCRIPT_DIR}/lib/perf_lib.sh"
# 无 perf_lib 时的日志兜底
if ! declare -f log_info >/dev/null 2>&1; then
    log_info() { echo "[INFO] $*"; }
    log_ok()   { echo "[ OK ] $*"; }
    log_warn() { echo "[WARN] $*"; }
    log_err()  { echo "[FAIL] $*"; }
fi

RESULTS_ROOT="${SCRIPT_DIR}/results"

usage() {
    cat <<'EOF'
clean_results.sh —— 一键清理测试产生的日志/结果文件（results/ 目录）

清理对象: results/ 下的运行产物（各 case 的 *.log / *.csv、run 级 workdir、combo_results.tsv、
          results.tsv、summary.txt、driver.log、latest 软链等）

用法:
  ./clean_results.sh                 # 清理全部 results/ 产物（交互确认）
  ./clean_results.sh <deviceId>      # 仅清理指定设备的产物
  ./clean_results.sh --dry-run       # 只列出将删除的内容，不实际删除
  ./clean_results.sh -y | --yes      # 跳过确认直接删除
  ./clean_results.sh --keep N        # 每个设备/parallel 仅保留最近 N 次运行
  ./clean_results.sh <dev> --keep 3 -y
EOF
}

ASSUME_YES=0
DRY_RUN=0
KEEP=0
DEVICE=""

while [ $# -gt 0 ]; do
    case "$1" in
        -y|--yes)   ASSUME_YES=1 ;;
        --dry-run)  DRY_RUN=1 ;;
        --keep)     shift; KEEP="${1:-0}" ;;
        --keep=*)   KEEP="${1#*=}" ;;
        -h|--help)  usage; exit 0 ;;
        -*)         log_err "未知选项 '$1' (见 --help)"; exit 2 ;;
        *)          DEVICE="$1" ;;
    esac
    shift
done

case "${KEEP}" in
    ''|*[!0-9]*) log_err "--keep 需要一个非负整数，得到 '${KEEP}'"; exit 2 ;;
esac

if [ ! -d "${RESULTS_ROOT}" ]; then
    log_info "无 results/ 目录，无需清理: ${RESULTS_ROOT}"
    exit 0
fi

# -----------------------------------------------------------------------------
# 收集待删除目标（TARGETS 数组，均为绝对路径，且必在 results/ 之内）
# -----------------------------------------------------------------------------
declare -a TARGETS=()

collect_all_under() {
    # 收集某目录下的所有直接子项（一次性全清）
    local base="$1" child
    for child in "${base}"/*; do
        [ -e "${child}" ] || [ -L "${child}" ] || continue
        TARGETS+=("${child}")
    done
}

collect_keep_latest() {
    # 在 base 下按 mtime 倒序保留最近 KEEP 个运行目录(<ts>/ 、master_*/ 、quick_master_*/)，
    # 其余加入删除列表。latest 软链不动(可能悬空，无害；full-clean 模式才会清)。
    local base="$1" d idx=0
    while IFS= read -r d; do
        d="${d%/}"
        [ -d "${d}" ] || continue
        [ "$(basename "${d}")" = "latest" ] && continue
        idx=$((idx + 1))
        if [ "${idx}" -gt "${KEEP}" ]; then
            TARGETS+=("${d}")
        fi
    done < <(ls -1dt "${base}"/*/ 2>/dev/null)
}

if [ -n "${DEVICE}" ]; then
    DEV_DIR="${RESULTS_ROOT}/${DEVICE}"
    if [ ! -d "${DEV_DIR}" ]; then
        log_warn "未找到设备结果目录: ${DEV_DIR}"
        exit 0
    fi
    if [ "${KEEP}" -gt 0 ]; then
        collect_keep_latest "${DEV_DIR}"
    else
        collect_all_under "${DEV_DIR}"
    fi
else
    if [ "${KEEP}" -gt 0 ]; then
        # 每个设备目录各自保留最近 KEEP 次运行
        for entry in "${RESULTS_ROOT}"/*/; do
            entry="${entry%/}"
            [ -d "${entry}" ] || continue
            case "$(basename "${entry}")" in
                parallel_*) : ;;   # parallel_* 是根级运行目录，下面统一按组处理
                *)          collect_keep_latest "${entry}" ;;
            esac
        done
        # parallel_* 作为一组，按 mtime 保留最近 KEEP 个
        idx=0
        while IFS= read -r d; do
            d="${d%/}"
            [ -d "${d}" ] || continue
            idx=$((idx + 1))
            [ "${idx}" -gt "${KEEP}" ] && TARGETS+=("${d}")
        done < <(ls -1dt "${RESULTS_ROOT}"/parallel_*/ 2>/dev/null)
    else
        collect_all_under "${RESULTS_ROOT}"
    fi
fi

# 去重 + 过滤空项，并做安全校验（必须在 RESULTS_ROOT 之下）
declare -a SAFE_TARGETS=()
for t in "${TARGETS[@]:-}"; do
    [ -z "${t}" ] && continue
    case "${t}" in
        "${RESULTS_ROOT}"/*) SAFE_TARGETS+=("${t}") ;;
        *) log_warn "跳过越界路径(安全保护): ${t}" ;;
    esac
done

if [ "${#SAFE_TARGETS[@]}" -eq 0 ]; then
    log_info "没有需要清理的内容。"
    exit 0
fi

# -----------------------------------------------------------------------------
# 预览
# -----------------------------------------------------------------------------
echo "=========================================================="
echo " 将清理以下 ${#SAFE_TARGETS[@]} 项 (根目录: ${RESULTS_ROOT})"
[ -n "${DEVICE}" ] && echo " 范围: 设备 ${DEVICE}"
[ "${KEEP}" -gt 0 ] && echo " 策略: 每目录保留最近 ${KEEP} 次运行"
echo "----------------------------------------------------------"
for t in "${SAFE_TARGETS[@]}"; do
    if command -v du >/dev/null 2>&1 && [ -e "${t}" ]; then
        printf '  %s\t%s\n' "$(du -sh "${t}" 2>/dev/null | cut -f1)" "${t#${SCRIPT_DIR}/}"
    else
        printf '  %s\n' "${t#${SCRIPT_DIR}/}"
    fi
done
echo "----------------------------------------------------------"
if command -v du >/dev/null 2>&1; then
    total="$(du -sch "${SAFE_TARGETS[@]}" 2>/dev/null | tail -1 | cut -f1)"
    echo " 合计约: ${total:-未知}"
fi
echo "=========================================================="

if [ "${DRY_RUN}" = "1" ]; then
    log_info "DRY-RUN: 仅预览，未删除任何文件。"
    exit 0
fi

# -----------------------------------------------------------------------------
# 确认 + 删除
# -----------------------------------------------------------------------------
if [ "${ASSUME_YES}" != "1" ]; then
    printf "确认删除以上内容? [y/N] "
    read -r ans
    case "${ans}" in
        y|Y|yes|YES) ;;
        *) log_info "已取消。"; exit 0 ;;
    esac
fi

fail=0
for t in "${SAFE_TARGETS[@]}"; do
    if rm -rf "${t}"; then
        :
    else
        log_err "删除失败: ${t}"
        fail=1
    fi
done

if [ "${fail}" = "0" ]; then
    log_ok "清理完成，共删除 ${#SAFE_TARGETS[@]} 项。"
else
    log_warn "清理结束，但部分项删除失败，请检查权限。"
    exit 1
fi
