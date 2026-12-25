#!/bin/bash
# ipmi_periodic_poweron.sh
# 通过 ipmitool 每隔 20 秒向目标服务器 BMC 发送一次开机指令 (chassis power on)
# 用法: bash ipmi_periodic_poweron.sh -H <BMC_IP> [-U <用户名>] [-P <密码>] [-I <接口>] [-t <秒数>] [--until-on]
# 示例: bash ipmi_periodic_poweron.sh -H 192.168.1.100 -U Administrator -P calvin
#       bash ipmi_periodic_poweron.sh -H 192.168.1.100 --until-on   # 开机成功后自动退出

set -euo pipefail

###############################################################################
# 配置
###############################################################################
BMC_IP=""
BMC_USER="Administrator"
BMC_PASS=""
IPMI_IF="lanplus"
INTERVAL=20
UNTIL_ON=0

###############################################################################
# 工具函数
###############################################################################
log_info()  { echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S') $*"; }
log_warn()  { echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S') $*" >&2; }
log_error() { echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S') $*" >&2; }

usage() {
    sed -n '2,7p' "$0"
    exit 1
}

require_ipmitool() {
    if ! command -v ipmitool >/dev/null 2>&1; then
        log_error "未找到 ipmitool, 请先安装: apt install ipmitool 或 yum install ipmitool"
        exit 1
    fi
}

###############################################################################
# 参数解析
###############################################################################
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -H) BMC_IP="$2";  shift 2 ;;
            -U) BMC_USER="$2"; shift 2 ;;
            -P) BMC_PASS="$2"; shift 2 ;;
            -I) IPMI_IF="$2"; shift 2 ;;
            -t) INTERVAL="$2"; shift 2 ;;
            --until-on) UNTIL_ON=1; shift ;;
            -h|--help) usage ;;
            *) log_error "未知参数: $1"; usage ;;
        esac
    done

    [[ -n "$BMC_IP" ]] || { log_error "缺少必填参数 -H <BMC_IP>"; usage; }
    [[ "$INTERVAL" =~ ^[0-9]+$ ]] && [[ "$INTERVAL" -gt 0 ]] || { log_error "-t 必须为正整数秒"; exit 1; }

}

# 未通过参数指定密码时, 隐藏输入
prompt_password() {
    if [[ -z "$BMC_PASS" ]]; then
        read -rsp "请输入 BMC (${BMC_IP}) 用户 ${BMC_USER} 的密码: " BMC_PASS
        echo
    fi
}

###############################################################################
# IPMI 操作
###############################################################################
# 发送一次开机指令, 返回 0 表示指令下发成功
send_power_on() {
    ipmitool -I "$IPMI_IF" -H "$BMC_IP" -U "$BMC_USER" -P "$BMC_PASS" chassis power on >/dev/null 2>&1
}

# 返回 0 表示主机电源已处于 on 状态
is_power_on() {
    local status
    status="$(ipmitool -I "$IPMI_IF" -H "$BMC_IP" -U "$BMC_USER" -P "$BMC_PASS" chassis power status 2>/dev/null || true)"
    [[ "$status" == *"on"* ]]
}

###############################################################################
# 主循环
###############################################################################
main() {
    parse_args "$@"
    require_ipmitool
    prompt_password

    trap 'echo; log_info "收到停止信号, 退出"; exit 0' INT TERM

    log_info "开始向 ${BMC_IP} (接口: ${IPMI_IF}) 每 ${INTERVAL} 秒发送一次开机指令$([[ $UNTIL_ON -eq 1 ]] && echo ', 检测到已开机后自动退出')"

    local count=0
    while true; do
        count=$((count + 1))

        if is_power_on; then
            log_info "第 ${count} 次: 主机已处于开机状态"
            if [[ $UNTIL_ON -eq 1 ]]; then
                log_info "目标已开机, 共发送 ${count} 次, 退出"
                exit 0
            fi
        elif send_power_on; then
            log_info "第 ${count} 次: 开机指令已发送"
        else
            log_warn "第 ${count} 次: 开机指令发送失败 (检查 BMC 网络/账号, 或主机本就已开机)"
        fi

        sleep "$INTERVAL"
    done
}

main "$@"
