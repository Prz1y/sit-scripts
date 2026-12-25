#!/bin/bash
# Power Check & On Tool
# 功能: 探测 BMC 下机器是否开机，若未开机则发送开机指令
# 用法: bash power_on.sh [-H <bmc_ip>] [-U <bmc_user>] [-P <bmc_pass>] [--dryrun] [--watch [interval]]
#
# 参数:
#   -H <ip>       BMC 管理口 IP (或设环境变量 BMC_IP)
#   -U <user>     BMC 用户名 (默认: admin 或设 BMC_USER)
#   -P <pass>     BMC 密码 (或设环境变量 BMC_PASS)
#   --dryrun      仅探测不执行开机操作
#   --watch [N]   持续监控模式，每 N 秒检查一次，默认 30 秒
#                 Ctrl+C 停止

set -o pipefail

# ===== 默认配置 =====
BMC_IP="${BMC_IP:-}"
BMC_USER="${BMC_USER:-admin}"
BMC_PASS="${BMC_PASS:-}"
DRYRUN=false
WATCH_MODE=false
WATCH_INTERVAL=30

# ===== 参数解析 =====
while [ $# -gt 0 ]; do
    case "$1" in
        -H) BMC_IP="$2"; shift 2 ;;
        -U) BMC_USER="$2"; shift 2 ;;
        -P) BMC_PASS="$2"; shift 2 ;;
        --dryrun) DRYRUN=true; shift ;;
        --watch)
            WATCH_MODE=true
            # 检查下一个参数是否为数字(间隔秒数)
            if [ -n "$2" ] && [ "$2" -eq "$2" ] 2>/dev/null; then
                WATCH_INTERVAL="$2"; shift
            fi
            shift
            ;;
        *) echo "[WARN] Unknown argument: $1"; shift ;;
    esac
done

if [ -z "${BMC_IP}" ] || [ -z "${BMC_PASS}" ]; then
    echo "[ERROR] Must provide -H <bmc_ip> and -P <bmc_pass> (or set BMC_IP/BMC_PASS)"
    exit 1
fi

# ===== 环境检查 =====
IPMITOOL=$(which ipmitool 2>/dev/null)
if [ -z "$IPMITOOL" ]; then
    echo "[ERROR] ipmitool not found. Please install ipmitool."
    exit 1
fi

# ===== 日志函数 =====
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

# ===== 核心: 单次检查并开机 =====
do_check() {
    local round="$1"
    local prefix=""
    if [ -n "${round}" ]; then
        prefix="#${round} "
    fi

    POWER_STATUS=$($IPMITOOL -H "${BMC_IP}" -U "${BMC_USER}" -P "${BMC_PASS}" chassis power status 2>&1)
    local EXIT_CODE=$?

    if [ $EXIT_CODE -ne 0 ]; then
        log "${prefix}[ERROR] Failed to query power status: ${POWER_STATUS}"
        return 1
    fi

    if echo "${POWER_STATUS}" | grep -qi "Chassis Power is on"; then
        log "${prefix}[OK] Power is ON."
        return 0
    fi

    if echo "${POWER_STATUS}" | grep -qi "Chassis Power is off"; then
        log "${prefix}[OFF] Power is OFF. Sending power ON command..."

        if [ "${DRYRUN}" = true ]; then
            log "${prefix}[DRYRUN] Would execute: chassis power on"
            return 0
        fi

        $IPMITOOL -H "${BMC_IP}" -U "${BMC_USER}" -P "${BMC_PASS}" chassis power on >/dev/null 2>&1
        EXIT_CODE=$?
        if [ $EXIT_CODE -ne 0 ]; then
            log "${prefix}[ERROR] Failed to send power ON command."
            return 1
        fi

        # 等待开机
        log "${prefix}[WAIT] Waiting for power on (max 120s)..."
        for i in $(seq 1 24); do
            sleep 5
            POWER_STATUS=$($IPMITOOL -H "${BMC_IP}" -U "${BMC_USER}" -P "${BMC_PASS}" chassis power status 2>&1)
            if echo "${POWER_STATUS}" | grep -qi "Chassis Power is on"; then
                log "${prefix}[ON] Machine powered ON (waited $((i * 5))s)."
                return 0
            fi
        done

        log "${prefix}[WARN] Power status still not 'on' after 120s."
        return 1
    fi

    log "${prefix}[WARN] Unknown power status: ${POWER_STATUS}"
    return 1
}

# ===== 主流程 =====
echo "=========================================="
echo "Power Check & On Tool"
echo "Time:       $(date '+%Y-%m-%d %H:%M:%S')"
echo "BMC IP:     ${BMC_IP}"
echo "BMC User:   ${BMC_USER}"
echo "Mode:       $( [ "${WATCH_MODE}" = true ] && echo "Watchdog (${WATCH_INTERVAL}s)" || echo "Single-shot" )"
echo "DryRun:     ${DRYRUN}"
echo "=========================================="
echo ""

if [ "${WATCH_MODE}" = true ]; then
    log "Watchdog started. Checking every ${WATCH_INTERVAL}s. Press Ctrl+C to stop."
    echo ""
    ROUND=0
    while true; do
        ROUND=$((ROUND + 1))
        do_check "${ROUND}"
        sleep "${WATCH_INTERVAL}"
    done
else
    do_check
fi
