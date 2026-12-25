#!/bin/bash
# =============================================================================
# pack_results.sh —— 打包 results/ 测试结果，自动剔除 recordstoreperf 副本
# -----------------------------------------------------------------------------
# 用法:
#   ./pack_results.sh                         # 打包整个 results/ 到当前工具目录下的 recordstoreperf_test_results_all_<时间戳>.tgz
#   ./pack_results.sh 0000:87:00.00           # 仅打包 results/<device>/
#   ./pack_results.sh results/<dev>/run_xxx   # 仅打包某次 run 目录
#   ./pack_results.sh /tmp/result.tgz         # 打包整个 results/ 到指定文件
#   ./pack_results.sh <scope> /tmp/result.tgz # 打包指定 scope 到指定文件
#   ./pack_results.sh --dry-run [scope]       # 只预览将删除的二进制副本，不打包
#
# 说明:
#   - 仅删除 results/**/workdir/recordstoreperf 副本，不删除仓库根的 ./recordstoreperf。
#   - 保留 workdir 下的 recordstoreperf.LOG*，用于排查 recordstoreperf 自身日志。
#   - tar 阶段额外 exclude */workdir/recordstoreperf 与 latest/quick_latest 软链。
# =============================================================================

if [ -z "${BASH_VERSION:-}" ] || shopt -qo posix 2>/dev/null; then
    exec bash "$0" "$@"
fi
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || pwd)"
RESULTS_ROOT="${SCRIPT_DIR}/results"

usage() {
    sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'
}

DRY_RUN=0
SCOPE=""
OUT=""

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --dry-run) DRY_RUN=1 ;;
        *.tgz|*.tar.gz)
            if [ -z "${OUT}" ]; then
                OUT="$1"
            else
                echo "[FAIL] 输出文件重复指定: ${OUT} / $1"
                exit 2
            fi
            ;;
        *)
            if [ -z "${SCOPE}" ]; then
                SCOPE="$1"
            else
                echo "[FAIL] scope 重复指定: ${SCOPE} / $1"
                exit 2
            fi
            ;;
    esac
    shift
done

if [ ! -d "${RESULTS_ROOT}" ]; then
    echo "[FAIL] 未找到 results 目录: ${RESULTS_ROOT}"
    exit 1
fi

resolve_scope() {
    local s="$1"
    if [ -z "${s}" ]; then
        printf '%s\n' "${RESULTS_ROOT}"
        return 0
    fi
    if [ -d "${s}" ]; then
        (cd "${s}" && pwd)
        return 0
    fi
    if [ -d "${SCRIPT_DIR}/${s}" ]; then
        (cd "${SCRIPT_DIR}/${s}" && pwd)
        return 0
    fi
    if [ -d "${RESULTS_ROOT}/${s}" ]; then
        (cd "${RESULTS_ROOT}/${s}" && pwd)
        return 0
    fi
    return 1
}

PACK_ROOT="$(resolve_scope "${SCOPE}")" || {
    echo "[FAIL] 找不到要打包的结果范围: ${SCOPE:-results}"
    echo "可用示例: ./pack_results.sh 0000:87:00.00 或 ./pack_results.sh results/<dev>/run_xxx"
    exit 2
}
RESULTS_ROOT_ABS="$(cd "${RESULTS_ROOT}" && pwd)"

# 安全保护：只允许打包 results/ 本身或其子目录。
case "${PACK_ROOT}" in
    "${RESULTS_ROOT_ABS}"|"${RESULTS_ROOT_ABS}"/*) ;;
    *)
        echo "[FAIL] 拒绝打包 results/ 之外的路径: ${PACK_ROOT}"
        exit 2
        ;;
esac

default_output_name() {   # <pack_root> -> recordstoreperf_test_results_<scope>_<ts>.tgz
    local root="$1" rel label ts
    ts=$(date +%Y%m%d_%H%M%S)
    if [ "${root}" = "${RESULTS_ROOT_ABS}" ]; then
        label="all"
    else
        rel="${root#${RESULTS_ROOT_ABS}/}"
        label=$(printf '%s' "${rel}" | sed 's#[/:]#_#g; s#[^A-Za-z0-9._-]#_#g; s#_\\+#_#g; s#^_##; s#_$##')
        [ -n "${label}" ] || label="scope"
    fi
    printf '%s/recordstoreperf_test_results_%s_%s.tgz\n' "${SCRIPT_DIR}" "${label}" "${ts}"
}

if [ -z "${OUT}" ]; then
    OUT="$(default_output_name "${PACK_ROOT}")"
fi
mkdir -p "$(dirname "${OUT}")" 2>/dev/null || true

command -v tar >/dev/null 2>&1 || { echo "[FAIL] 本地缺少 tar"; exit 2; }

declare -a BIN_COPIES=()
while IFS= read -r f; do
    [ -n "${f}" ] && BIN_COPIES+=("${f}")
done < <(find "${PACK_ROOT}" -path '*/workdir/recordstoreperf' -type f 2>/dev/null)

echo "=========================================================="
echo " 结果打包范围: ${PACK_ROOT}"
echo " 输出文件:     ${OUT}"
echo " 将剔除副本:   ${#BIN_COPIES[@]} 个 workdir/recordstoreperf"
echo "=========================================================="

if [ "${#BIN_COPIES[@]}" -gt 0 ]; then
    for f in ${BIN_COPIES[@]+"${BIN_COPIES[@]}"}; do
        if command -v du >/dev/null 2>&1; then
            printf '  %s\t%s\n' "$(du -sh "${f}" 2>/dev/null | cut -f1)" "${f#${SCRIPT_DIR}/}"
        else
            printf '  %s\n' "${f#${SCRIPT_DIR}/}"
        fi
    done
fi

if [ "${DRY_RUN}" = "1" ]; then
    echo "[INFO] DRY-RUN: 未删除副本，未生成压缩包。"
    exit 0
fi

cleanup_fail=0
for f in ${BIN_COPIES[@]+"${BIN_COPIES[@]}"}; do
    if rm -f "${f}"; then
        :
    else
        echo "[WARN] 删除失败，将依赖 tar exclude 跳过: ${f}"
        cleanup_fail=1
    fi
done

PACK_PARENT="$(cd "$(dirname "${PACK_ROOT}")" && pwd)"
PACK_BASE="$(basename "${PACK_ROOT}")"

# COPYFILE_DISABLE + --no-xattrs: 避免 macOS 生成 ._ 文件与 xattr 头噪声
COPYFILE_DISABLE=1 tar --no-xattrs -czf "${OUT}" -C "${PACK_PARENT}" \
    --exclude='*/workdir/recordstoreperf' \
    --exclude='latest' \
    --exclude='quick_latest' \
    --exclude='*/latest' \
    --exclude='*/quick_latest' \
    "${PACK_BASE}"

if [ ! -f "${OUT}" ]; then
    echo "[FAIL] 打包失败"
    exit 1
fi

if tar tzf "${OUT}" | grep -q '/workdir/recordstoreperf$'; then
    echo "[FAIL] 安全校验失败: 压缩包中仍包含 workdir/recordstoreperf"
    exit 1
fi
if tar tzf "${OUT}" | grep -Eq '(^|/)(latest|quick_latest)$'; then
    echo "[FAIL] 安全校验失败: 压缩包中仍包含 latest/quick_latest 软链"
    exit 1
fi

FILE_CNT=$(tar tzf "${OUT}" | grep -vc '/$')
SIZE_KB=$(( $(wc -c < "${OUT}" | tr -d ' ') / 1024 ))

echo "=========================================================="
echo " 结果打包完成"
echo "   文件: ${OUT}"
echo "   内容: ${FILE_CNT} 个文件 / ${SIZE_KB} KB"
if [ "${cleanup_fail}" = "1" ]; then
    echo "   注意: 部分副本删除失败，但已通过 tar exclude 防止进入压缩包"
fi
echo "=========================================================="
