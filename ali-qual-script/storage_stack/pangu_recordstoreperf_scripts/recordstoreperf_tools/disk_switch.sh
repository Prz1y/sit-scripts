#!/bin/bash
# =============================================================================
# disk_switch.sh —— 测试盘驱动态切换（用户态 <-> 内核态），切换前做 env_check 预检
# -----------------------------------------------------------------------------
# 语义:
#   to-kernel  : 用户态(uio_pci_generic) -> 内核态(nvme)   —— 交回内核，可读 id-ns/LBA/容量
#   to-user    : 内核态(nvme)            -> 用户态(uio_pci_generic) —— 交给 recordstoreperf 测试
# 切换前默认调用 env_check（只读）打印该盘当前状态（驱动/当前 LBA 格式/型号等），
# 让你在动手前确认对象与格式无误；可用 --no-check 跳过。
#
# 用法:
#   sudo ./disk_switch.sh to-kernel <bdf> [选项]
#   sudo ./disk_switch.sh to-user   <bdf> [选项]
# 选项:
#   --no-check   跳过切换前的 env_check 预检
#   --dry-run    只打印计划与预检，不实际切换
#   -y|--yes     跳过确认
# 说明: <bdf> 接受 recordstoreperf 格式(0000:87:00.00) 或 sysfs 格式(0000:87:00.0)。
#       实际驱动绑定复用 disk_bind_one_disk.sh；需要 root。
# =============================================================================

if [ -z "${BASH_VERSION:-}" ] || shopt -qo posix 2>/dev/null; then
    exec bash "$0" "$@"
fi
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || pwd)"
[ -f "${SCRIPT_DIR}/lib/perf_lib.sh" ] && source "${SCRIPT_DIR}/lib/perf_lib.sh"
if ! declare -f log_info >/dev/null 2>&1; then
    log_info(){ echo "[INFO] $*"; }; log_ok(){ echo "[ OK ] $*"; }
    log_warn(){ echo "[WARN] $*"; }; log_err(){ echo "[FAIL] $*"; }
fi

usage() { sed -n '3,26p' "$0" | sed 's/^# \{0,1\}//'; }

# 归一化为 sysfs BDF（去掉 recordstoreperf 末尾多余的 0）
normalize_sysfs_bdf() { echo "$1" | sed 's/\.\([0-9]\)[0-9]$/.\1/'; }
cur_driver() { basename "$(readlink "/sys/bus/pci/devices/$1/driver" 2>/dev/null)" 2>/dev/null; }

MODE=""; RAW_BDF=""; UDRIVER="uio_pci_generic"; NO_CHECK=0; DRY_RUN=0; ASSUME_YES=0
while [ $# -gt 0 ]; do
    case "$1" in
        to-kernel|to-user) MODE="$1" ;;
        --no-check) NO_CHECK=1 ;;
        --dry-run)  DRY_RUN=1 ;;
        -y|--yes)   ASSUME_YES=1 ;;
        -h|--help)  usage; exit 0 ;;
        -*) log_err "未知选项: $1 (见 --help)"; exit 2 ;;
        *)  if [ -z "${MODE}" ]; then
                log_err "未知动作: $1 (应为 to-kernel|to-user)"; exit 2
            elif [ -z "${RAW_BDF}" ]; then
                RAW_BDF="$1"
            else
                log_err "多余参数: $1"; exit 2
            fi ;;
    esac
    shift
done

[ -n "${MODE}" ] || { log_err "缺少动作 to-kernel|to-user"; usage; exit 2; }
[ -n "${RAW_BDF}" ] || { log_err "缺少设备 BDF"; usage; exit 2; }
case "${UDRIVER}" in uio_pci_generic) ;; *) log_err "不支持的用户态驱动: ${UDRIVER}"; exit 2 ;; esac

BDF=$(normalize_sysfs_bdf "${RAW_BDF}")
[ -d "/sys/bus/pci/devices/${BDF}" ] || { log_err "sysfs 无此设备: ${BDF} (原始输入 ${RAW_BDF})"; exit 2; }

if [ "${MODE}" = "to-kernel" ]; then
    TARGET="nvme"
else
    TARGET="${UDRIVER}"
fi
CURRENT="$(cur_driver "${BDF}")"; CURRENT="${CURRENT:-<无>}"

echo "=========================================================="
echo " 盘驱动切换  ${MODE}"
echo "   设备:      ${BDF}  (原始输入 ${RAW_BDF})"
echo "   当前驱动:  ${CURRENT}"
echo "   目标驱动:  ${TARGET}"
echo "=========================================================="

# -------- 切换前预检 (env_check，只读) --------
if [ "${NO_CHECK}" != "1" ] && [ -x "${SCRIPT_DIR}/env_check.sh" ]; then
    echo; echo ">>> 切换前预检 (env_check ${BDF})"
    bash "${SCRIPT_DIR}/env_check.sh" "${BDF}" || log_warn "env_check 预检返回非 0（不阻断切换）"
fi

if [ "${CURRENT}" = "${TARGET}" ]; then
    log_ok "当前已是目标驱动 ${TARGET}，无需切换。"
    exit 0
fi

if [ "${DRY_RUN}" = "1" ]; then
    echo; log_info "DRY-RUN: 将执行 -> ${SCRIPT_DIR}/disk_bind_one_disk.sh ${TARGET} ${BDF}（未实际切换）"
    exit 0
fi

[ "$(id -u)" -eq 0 ] || log_warn "非 root，驱动绑定很可能失败，建议 sudo 运行"

if [ "${ASSUME_YES}" != "1" ]; then
    printf "确认将 %s 从 [%s] 切到 [%s]? [y/N] " "${BDF}" "${CURRENT}" "${TARGET}" >&2
    read -r ans; case "${ans}" in y|Y|yes|YES) ;; *) log_info "已取消"; exit 0 ;; esac
fi

# -------- 执行切换（复用 disk_bind_one_disk.sh）--------
echo; echo ">>> 切换中: ${CURRENT} -> ${TARGET}"
if ! bash "${SCRIPT_DIR}/disk_bind_one_disk.sh" "${TARGET}" "${BDF}"; then
    log_err "驱动绑定失败"; exit 1
fi
sleep 2

NEW="$(cur_driver "${BDF}")"; NEW="${NEW:-<无>}"
if [ "${NEW}" = "${TARGET}" ]; then
    log_ok "切换成功: ${BDF} 现在绑定 ${NEW}"
else
    log_err "切换后驱动为 ${NEW}，与目标 ${TARGET} 不符，请检查"; exit 1
fi

