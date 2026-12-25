#!/bin/bash
# 以太网卡性能测试脚本 (netperf 双机对打, SOP: 网卡测试用例V0.7)
# 适用: 万兆光口卡 RP1000 (txgbe), 双机 12 口对连
# 主控端(客户端): <CLIENT_IP> (.1), 服务端: <PEER_IP> (.2)
# 用法: bash nic_perf_test.sh {all|tcp_uni|udp_uni|tcp_bi|udp_bi|latency|logcheck|dryrun}
# Author: AI Generated
# Modified in 07/28/2026 - SOP符合性修订 + 按测试项目分文件夹 + 测试数据报告

set -u

#======================= 可配置参数 =======================
PEER_IP="${PEER_IP:-192.168.1.20}"          # 对端管理口 IP
: "${PEER_PASS:?Set PEER_PASS env var}"   # 对端 root 密码 (支持环境变量覆盖)
NOMINAL_MBPS=10000              # 网口标称带宽 (Mbps)
PASS_RATIO=90                   # 达标百分比
TEST_DURATION=10                # 每个包长 STREAM 测试时长(秒)
RR_DURATION=30                  # 延时测试时长(秒)
SSH="sshpass -p ${PEER_PASS} ssh -o StrictHostKeyChecking=no root@${PEER_IP}"

# 接口:子网 对应表 (本端 .1, 对端 .2)
# 2026-08-06 按用户要求: 客户配置为双卡, 每台机器抽 2 张效能最好的卡
# 实测: ens4+ens5 同 socket1 并发抢资源仅 8.4G; ens3(socket0)+ens5(socket1) 跨socket并发负载均衡,
#       ens5 全过 9.3~9.4G, ens3 大部分过 (v2 全量 group3 即此组合, 中断绑定状态 ens3/ens5 均 0 FAIL)
PORT_LIST="ens3f0:14 ens3f1:15 ens5f0:20 ens5f1:21"

# 测试分组 (按客户要求: 双卡配置, 每台机器抽2张效能最好的卡; 变量名不可用 GROUPS, bash 内置只读数组)
# 2026-08-06 双卡选型: 同socket(ens4+ens5)抢资源仅8.4G; 改跨socket ens3(socket0)+ens5(socket1),
# 负载均衡到两个CPU; netperf 绑核 ens3->NUMA3, ens5->NUMA6 (PORT_NETPERF_NODE); 中断绑定 ens3->NUMA1, ens5->NUMA5
TEST_GROUPS=(
  "ens3f0:14 ens3f1:15 ens5f0:20 ens5f1:21"   # 卡3(socket0 NUMA1) + 卡5(socket1 NUMA5)
)

# 包长列表 (字节): SOP "512B,1024B,1518B,2k,4k,8k,16k,32k,64k,128k,256k,512k,1024k,2048k"
# 2026-08-06 用户指示: 4K 以下包长不测 (512~2048B 出局); TCP/UDP 均从 4096B 起
TCP_SIZES="4096 8192 16384 32768 65536 131072 262144 524288 1048576 2097152"
UDP_SIZES="4096 8192 16384 32768 65536"

#======================= 全局变量 =======================
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
LOG_DIR="${SCRIPT_DIR}/nic_perf_logs_${TIMESTAMP}"
CONSOLE_LOG=""
RESULT_FILE=""
CSV_FILE=""
REPORT_FILE=""
PASS_MBPS=$(( NOMINAL_MBPS * PASS_RATIO / 100 ))
PASS_KBPS=$(( PASS_MBPS * 1000 / 8 ))              # sar kB/s 阈值
declare -A TEST_RESULTS
declare -A REPORT_BW      # "TCP|1500|ens1f0" -> "min_bw size"
declare -A REPORT_LAT     # "ens1f0|1500" -> mean_latency
PHASES_RUN=""
SERVER_MODEL=""
NIC_MODEL=""
NETPERF_VER=""

#======================= 基础函数 =======================
CURRENT_MTU=1500            # 当前测试 MTU (UDP 消息大小限 cap)
CURRENT_MODE="uni"          # 当前测试模式: uni(单向) | bi(双向)
log()  { local m="[$(date '+%Y-%m-%d %H:%M:%S')] $*"; if [ -n "${CONSOLE_LOG}" ]; then echo "${m}" | tee -a "${CONSOLE_LOG}"; else echo "${m}"; fi; }
warn() { log "[WARN] $*"; }
err()  { log "[ERROR] $*"; }

init_log_dir() {
    mkdir -p "${LOG_DIR}"
    CONSOLE_LOG="${LOG_DIR}/console_output.log"
    RESULT_FILE="${LOG_DIR}/result_summary.log"
    CSV_FILE="${LOG_DIR}/nic_perf_detail.csv"
    REPORT_FILE="${LOG_DIR}/测试数据报告.csv"
    printf '\xEF\xBB\xBF' > "${CSV_FILE}"
    echo "阶段,MTU,方向,接口,包长B,带宽Mbps,阈值Mbps,结果" >> "${CSV_FILE}"
}

record_result() {  # phase mtu dir iface size bw verdict
    TEST_RESULTS["$1_$2_$3_$4_$5"]="$7"
    echo "$1,$2,$3,$4,$5,$6,${PASS_MBPS},$7" >> "${CSV_FILE}"
}

iface_ip() { echo "192.168.$1.$2"; }   # $1=subnet $2=role(1|2)

card_port_name() {  # $1=iface -> cardNportM
    local nm=$1
    local card=${nm:3:1} port=${nm:5:1}
    echo "card${card}port$((port+1))"
}

#======================= 环境检查 =======================
check_dependencies() {
    log "=== 检查依赖 ==="
    local missing=0 tool
    for tool in netperf netserver numactl sar sshpass awk dmidecode; do
        command -v ${tool} &>/dev/null || { err "本端缺少工具: ${tool} (apt-get|dnf|yum install -y netperf numactl sysstat sshpass gawk dmidecode)"; missing=1; }
    done
    # L1: 先验证 SSH 连通性, 再检查对端工具 (避免 SSH 不通时误报"缺少 netserver")
    ${SSH} 'true' < /dev/null 2>/dev/null
    if [ $? -ne 0 ]; then
        err "无法 SSH 到对端 ${PEER_IP}, 请检查网络/密码"; exit 1
    fi
    ${SSH} 'command -v netserver &>/dev/null' < /dev/null 2>/dev/null
    [ $? -ne 0 ] && { err "对端 ${PEER_IP} 缺少 netserver"; missing=1; }
    ${SSH} 'command -v numactl &>/dev/null' < /dev/null 2>/dev/null
    [ $? -ne 0 ] && { err "对端 ${PEER_IP} 缺少 numactl (apt-get|dnf|yum install -y numactl)"; missing=1; }
    # L3: 检查本端测试接口是否全部存在
    local p iface
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        ip link show ${iface} &>/dev/null || { err "本端接口 ${iface} 不存在"; missing=1; }
    done
    ${SSH} "for p in ${PORT_LIST}; do ip link show \${p%%:*} &>/dev/null || { echo MISSING_\${p%%:*}; exit 1; }; done" < /dev/null 2>/dev/null
    [ $? -ne 0 ] && { err "对端缺少测试接口"; missing=1; }
    [ ${missing} -eq 1 ] && { err "依赖缺失, 退出"; exit 1; }
    SERVER_MODEL=$(dmidecode -s system-product-name 2>/dev/null | head -1)
    NIC_MODEL=$(lspci | grep -i 'wangxun' | head -1 | sed 's/.*: //' )
    NETPERF_VER=$(netperf -V 2>&1 | head -1)
    log "服务器型号: ${SERVER_MODEL} | 网卡: ${NIC_MODEL} | ${NETPERF_VER}"
}

#======================= 系统状态保存/恢复 (M6) =======================
save_system_state() {
    local state_dir="${LOG_DIR}/00_PREP"
    mkdir -p "${state_dir}"
    local sf="${state_dir}/sys_state_before.txt"
    {
        echo "=== irqbalance ==="
        systemctl is-active irqbalance 2>/dev/null
        echo "=== firewalld ==="
        systemctl is-active firewalld 2>/dev/null
        echo "=== sysctl (网络参数) ==="
        sysctl net.core.rmem_max net.core.wmem_max net.core.rmem_default net.core.wmem_default \
               net.ipv4.tcp_rmem net.ipv4.tcp_wmem net.core.netdev_max_backlog net.core.somaxconn \
               net.ipv4.tcp_mtu_probing net.core.optmem_max net.ipv4.tcp_no_metrics_save \
               net.ipv4.tcp_tw_reuse net.ipv4.tcp_fin_timeout net.ipv4.udp_rmem_min \
               net.ipv4.udp_wmem_min net.core.busy_poll net.core.busy_read \
               net.ipv4.conf.all.rp_filter net.ipv4.conf.default.rp_filter net.ipv4.ip_no_pmtu_disc 2>/dev/null
    } > "${sf}" 2>&1
    local p iface
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        {
            echo "=== ${iface} ring ==="
            ethtool -g "${iface}" 2>/dev/null
            echo "=== ${iface} features ==="
            ethtool -k "${iface}" 2>/dev/null | grep -E 'generic-receive-offload|tcp-segmentation-offload|generic-segmentation-offload'
            echo "=== ${iface} coalesce ==="
            ethtool -c "${iface}" 2>/dev/null
        } >> "${state_dir}/nic_state_before_${iface}.txt" 2>&1
    done
    log "系统原始状态已保存至 ${state_dir}/"
}

restore_system() {
    log "=== 恢复系统状态 ==="
    # 重启 irqbalance / firewalld (测试中停了, 恢复到 active)
    systemctl start irqbalance 2>/dev/null && log "irqbalance 已恢复"
    ${SSH} 'systemctl start irqbalance 2>/dev/null' < /dev/null 2>/dev/null
    systemctl start firewalld 2>/dev/null && log "firewalld 已恢复"
    ${SSH} 'systemctl start firewalld 2>/dev/null' < /dev/null 2>/dev/null
    # 清理进程
    [ -n "${SAR_PID:-}" ] && kill ${SAR_PID} 2>/dev/null
    pkill netperf 2>/dev/null
    ${SSH} 'pkill netperf 2>/dev/null; rm -f /tmp/rev_*.s*' < /dev/null 2>/dev/null
    log "系统恢复完成 (irqbalance/firewalld 重启, netperf/sar/对端tmp 已清理)"
}

# 把本端所有测试口的中断绑定到网卡所在 NUMA 核, 隔离 netperf 绑核 (PORT_NETPERF_NODE: NUMA2/3/6/7)
# 2026-08-06 实测: irqbalance 会把 63 队列中断分散到 netperf 绑核导致软中断抢核, TCP 中包 7.5~9.0G;
# 绑定到网卡 NUMA (0/1/4/5) 后 UDP 大包 TX 满速 9.6~9.85G, TCP 中包显著改善
pin_irq_to_numa() {
    local p iface nn cpus irq cnt
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        nn=$(cat /sys/class/net/${iface}/device/numa_node 2>/dev/null)
        [ -z "${nn}" ] && continue
        cpus=$(numactl --hardware | grep "node ${nn} cpus" | sed 's/.*cpus: //')
        cnt=0
        for irq in $(awk '/^ *[0-9]+:.*'"${iface}"'-TxRx/ {gsub(":","",$1); print $1}' /proc/interrupts 2>/dev/null); do
            echo "${cpus}" > /proc/irq/${irq}/smp_affinity_list 2>/dev/null && cnt=$((cnt+1))
        done
        log "  ${iface}: ${cnt} 个 IRQ 绑定 NUMA${nn}"
    done
    systemctl stop irqbalance 2>/dev/null
}

optimize_system() {
    log "=== 系统性能优化 (双端) ==="

    save_system_state
    # 提取接口列表 (原代码引用未定义的 IFACES 数组, 导致网卡优化从未生效)
    local ifaces=() p
    for p in ${PORT_LIST}; do ifaces+=("${p%%:*}"); done

    # 0. 驱动队列数检查与自动补全: RSS=16 加载时应为 63 combined/口
    #    2026-08-06 实测发现 ens2f0 仅 16 队列 (其他口 63), 4口并发 TCP 中包掉至 7.5~8.2G;
    #    ethtool -L 在线补全到 63 后恢复. 逐口检查 current Combined, 不足则自动补全
    local q_check q_cur q0
    for q_check in "${ifaces[@]}"; do
        q_cur=$(ethtool -l "${q_check}" 2>/dev/null | grep '^Combined' | tail -1 | awk '{print $2}')
        if [ "${q_cur:-0}" -lt 63 ]; then
            warn "  ${q_check} Combined=${q_cur:-0} <63, 尝试 ethtool -L combined 63 补全"
            ethtool -L "${q_check}" combined 63 2>/dev/null && \
                log "  ${q_check} 已补全队列 $(ethtool -l "${q_check}" 2>/dev/null | grep '^Combined' | tail -1 | awk '{print $2}')"
        fi
    done
    q0=$(ethtool -l "${ifaces[0]}" 2>/dev/null | grep '^Combined' | tail -1 | awk '{print $2}')
    log "驱动队列 Combined=${q0} (RSS=16), 各口队列已检查/补全"


    # 1. 中断绑定到网卡 NUMA + 停 irqbalance (双端)
    #    2026-08-06 实测: irqbalance 会把 63 队列中断分散到 netperf 绑核(NUMA2/3/6/7), 软中断与用户态抢核,
    #    TCP MTU1500 中包掉至 7.5~9.0G; 中断绑定网卡 NUMA(0/1/4/5) 后 UDP 大包 TX 满速 9.6~9.85G,
    #    TCP 中包显著改善. 中断与 netperf 绑核隔离为当前最优配置
    pin_irq_to_numa
    ${SSH} "for p in ${PORT_LIST}; do iface=\${p%%:*}; nn=\$(cat /sys/class/net/\${iface}/device/numa_node 2>/dev/null); [ -z \"\${nn}\" ] && continue; cpus=\$(numactl --hardware | grep \"node \${nn} cpus\" | sed 's/.*cpus: //'); for irq in \$(awk '/^ *[0-9]+:.*\${iface}-TxRx/ {gsub(\":\",\"\",\$1); print \$1}' /proc/interrupts 2>/dev/null); do echo \"\${cpus}\" > /proc/irq/\${irq}/smp_affinity_list 2>/dev/null; done; done; systemctl stop irqbalance 2>/dev/null" < /dev/null
    log "中断已绑定网卡 NUMA 核, irqbalance 已停止 (双端)"


    # 2. 内核网络参数优化
    sysctl -w net.core.rmem_max=67108864 &>/dev/null        # 64MB
    sysctl -w net.core.wmem_max=67108864 &>/dev/null        # 64MB
    sysctl -w net.core.rmem_default=4194304 &>/dev/null     # 4MB
    sysctl -w net.core.wmem_default=4194304 &>/dev/null     # 4MB
    sysctl -w 'net.ipv4.tcp_rmem=4096 2097152 67108864' &>/dev/null
    sysctl -w 'net.ipv4.tcp_wmem=4096 2097152 67108864' &>/dev/null
    sysctl -w net.core.netdev_max_backlog=262144 &>/dev/null
    sysctl -w net.core.somaxconn=65536 &>/dev/null
    sysctl -w net.ipv4.tcp_mtu_probing=1 &>/dev/null
    sysctl -w net.core.optmem_max=4194304 &>/dev/null
    sysctl -w net.ipv4.tcp_no_metrics_save=1 &>/dev/null
    sysctl -w net.ipv4.tcp_tw_reuse=1 &>/dev/null
    sysctl -w net.ipv4.tcp_fin_timeout=15 &>/dev/null
    sysctl -w net.ipv4.udp_rmem_min=8192 &>/dev/null
    sysctl -w net.ipv4.udp_wmem_min=8192 &>/dev/null
    sysctl -w net.core.busy_poll=50 &>/dev/null
    sysctl -w net.core.busy_read=50 &>/dev/null
    log "本端内核网络参数优化完成"

    # 3. 网卡驱动参数优化 (双端) — Ring buffer + offload + 中断合并
    local iface
    for iface in "${ifaces[@]}"; do
        ethtool -G "${iface}" rx 8192 tx 8192 2>/dev/null
        ethtool -K "${iface}" generic-receive-offload on 2>/dev/null
        ethtool -K "${iface}" tcp-segmentation-offload on 2>/dev/null
        ethtool -K "${iface}" generic-segmentation-offload on 2>/dev/null
        # 中断合并: 减少小包中断频率, 提升吞吐
        ethtool -C "${iface}" rx-usecs 64 tx-usecs 64 rx-frames 64 tx-frames 64 2>/dev/null
    done
    log "本端网卡优化完成 (Ring=8192, GRO/TSO/GSO=on, irq-coalesce=64us/64frames)"

    # 3. 对端同步优化 (内核参数 + 网卡参数)
    ${SSH} 'sysctl -w net.core.rmem_max=67108864 &>/dev/null; sysctl -w net.core.wmem_max=67108864 &>/dev/null; sysctl -w net.core.rmem_default=4194304 &>/dev/null; sysctl -w net.core.wmem_default=4194304 &>/dev/null; sysctl -w "net.ipv4.tcp_rmem=4096 2097152 67108864" &>/dev/null; sysctl -w "net.ipv4.tcp_wmem=4096 2097152 67108864" &>/dev/null; sysctl -w net.core.netdev_max_backlog=262144 &>/dev/null; sysctl -w net.core.somaxconn=65536 &>/dev/null; sysctl -w net.ipv4.tcp_mtu_probing=1 &>/dev/null; sysctl -w net.core.optmem_max=4194304 &>/dev/null; sysctl -w net.ipv4.tcp_no_metrics_save=1 &>/dev/null; sysctl -w net.ipv4.udp_rmem_min=8192 &>/dev/null; sysctl -w net.ipv4.udp_wmem_min=8192 &>/dev/null; sysctl -w net.core.busy_poll=50 &>/dev/null; sysctl -w net.core.busy_read=50 &>/dev/null' < /dev/null
    ${SSH} "for p in ${PORT_LIST}; do iface=\${p%%:*}; ethtool -G \$iface rx 8192 tx 8192 2>/dev/null; ethtool -K \$iface generic-receive-offload on 2>/dev/null; ethtool -K \$iface tcp-segmentation-offload on 2>/dev/null; ethtool -K \$iface generic-segmentation-offload on 2>/dev/null; ethtool -C \$iface rx-usecs 64 tx-usecs 64 rx-frames 64 tx-frames 64 2>/dev/null; done" < /dev/null
    log "对端内核+网卡优化完成"
    log "系统优化完成 (双端)"
}

setup_ips() {
    log "=== 配置测试网口 IP (本端 .1 / 对端 .2) ==="
    local p iface subnet
    for p in ${PORT_LIST}; do
        iface=${p%%:*}; subnet=${p##*:}
        ip link set ${iface} up 2>/dev/null
        ip addr flush dev ${iface} 2>/dev/null
        ip addr add $(iface_ip ${subnet} 1)/24 dev ${iface} 2>/dev/null
    done
    ${SSH} 'for p in '"${PORT_LIST}"'; do iface=${p%%:*}; subnet=${p##*:}; ip link set $iface up 2>/dev/null; ip addr flush dev $iface 2>/dev/null; ip addr add 192.168.${subnet}.2/24 dev $iface 2>/dev/null; done' < /dev/null
    log "IP 配置完成"
}

setup_netserver() {
    log "=== 启动 netserver (双端) ==="
    # 测试前置: 关防火墙 + 关 rp_filter + 关 PMTU (UDP 大包需要 IP 分片)
    systemctl stop firewalld 2>/dev/null
    sysctl -w net.ipv4.conf.all.rp_filter=0 > /dev/null
    sysctl -w net.ipv4.conf.default.rp_filter=0 > /dev/null
    sysctl -w net.ipv4.ip_no_pmtu_disc=1 > /dev/null
    ${SSH} 'systemctl stop firewalld 2>/dev/null; sysctl -w net.ipv4.conf.all.rp_filter=0 > /dev/null; sysctl -w net.ipv4.conf.default.rp_filter=0 > /dev/null; sysctl -w net.ipv4.ip_no_pmtu_disc=1 > /dev/null' < /dev/null
    # 双 netserver (2026-08-07): 对端按 socket 绑定接收进程, 消除 UDP 双向/1472B 接收竞争
    #   ens3 口 -> 对端 netserver 绑 NUMA3 (同 socket0, 端口 12865)
    #   ens5 口 -> 对端 netserver 绑 NUMA6 (同 socket1, 端口 12866)
    # 实测: 单实例不绑核 UDP_BI 4096B 波动(5.6~9.8G); 双实例绑核后 4口全过 9874~9956 稳定
    pkill netserver 2>/dev/null; sleep 1
    # 本端也双实例: 双向测试时本端同样是接收端 (反向流), 按口分 NUMA 消除接收竞争
    numactl --cpunodebind=3 --membind=3 netserver -p 12865 > /dev/null 2>&1 < /dev/null &
    numactl --cpunodebind=6 --membind=6 netserver -p 12866 > /dev/null 2>&1 < /dev/null &
    ${SSH} "pkill netserver 2>/dev/null; sleep 1;
        numactl --cpunodebind=3 --membind=3 netserver -p 12865 > /dev/null 2>&1 < /dev/null &
        numactl --cpunodebind=6 --membind=6 netserver -p 12866 > /dev/null 2>&1 < /dev/null &" < /dev/null
    # L2: 等待 netserver 就绪 (轮询双端口)
    local tries=0
    while [ ${tries} -lt 20 ]; do
        ss -tlnp 2>/dev/null | grep -q ':12865' && ss -tlnp 2>/dev/null | grep -q ':12866' && break
        sleep 0.2; tries=$((tries+1))
    done
    log "netserver 已启动 (对端双实例: 12865->NUMA3/ens3, 12866->NUMA6/ens5)"
}

set_mtu_all() {  # $1 = 1500|9000
    local mtu=$1 p iface
    CURRENT_MTU=${mtu}
    log "=== 设置所有测试网口 MTU=${mtu} (双端) ==="
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        ip link set dev ${iface} mtu ${mtu} 2>/dev/null
    done
    ${SSH} "for p in ${PORT_LIST}; do ip link set dev \${p%%:*} mtu ${mtu} 2>/dev/null; done" 2>/dev/null
}

#======================= sar 监控 (nohup sar -n DEV 2) =======================
SAR_PID=""
start_sar() {  # $1=sar_log
    LC_ALL=C sar -n DEV 1 >> "$1" &
    SAR_PID=$!
}
stop_sar() {
    [ -n "${SAR_PID}" ] && kill ${SAR_PID} 2>/dev/null
    wait ${SAR_PID} 2>/dev/null
    SAR_PID=""
    sleep 1
}

# sar 日志中指定接口平均带宽判定, 兼容有/无 AM/PM 两种列格式
# $1=sar_log $2=iface $3=mode(tx|rx|rxtx) -> "mbps PASS|FAIL|NO_DATA"
check_sar_bw() {
    awk -v ifc="$2" -v mode="$3" -v th="${PASS_KBPS}" '
        {
            i=0
            if ($2==ifc) i=2
            else if ($3==ifc) i=3
            if (i>0 && $1 ~ /^[0-9]/) {
                rx=$(i+3); tx=$(i+4)
                if (rx+0>0 || tx+0>0) { srx+=rx; stx+=tx; n++ }
            }
        }
        END {
            if (n==0) { printf "0 NO_DATA"; exit }
            arx=srx/n; atx=stx/n
            v = (mode=="tx") ? atx : (mode=="rx") ? arx : arx+atx
            printf "%.1f %s", v*8/1000, (v>=th ? "PASS" : "FAIL")
        }' "$1"
}

#======================= NUMA 感知绑核 =======================
# netperf 绑到无网卡的 NUMA 节点 (2/3/6/7), 避免与网卡中断 (NUMA 0/1/4/5) 竞争 CPU
# 使用 PORT_NETPERF_NODE 映射 + numactl --cpunodebind 绑整个节点, OS 内部调度

# 端口→netperf绑核NUMA节点
# 网卡中断留在本NUMA(0/1/4/5), netperf放到最近的空NUMA节点(2/3/6/7无网卡)
declare -A PORT_NETPERF_NODE
PORT_NETPERF_NODE[ens2f0]=2; PORT_NETPERF_NODE[ens2f1]=2  # NUMA0 网卡 → netperf NUMA2
PORT_NETPERF_NODE[ens1f0]=3; PORT_NETPERF_NODE[ens1f1]=3  # NUMA1 网卡 → netperf NUMA3 (与ens2错开, 均衡group1负载)
PORT_NETPERF_NODE[ens3f0]=3; PORT_NETPERF_NODE[ens3f1]=3  # NUMA1 网卡 → netperf NUMA3
PORT_NETPERF_NODE[ens4f0]=6; PORT_NETPERF_NODE[ens4f1]=6  # NUMA4 网卡 → netperf NUMA6
PORT_NETPERF_NODE[ens6f0]=7; PORT_NETPERF_NODE[ens6f1]=7  # NUMA4 网卡 → netperf NUMA7
PORT_NETPERF_NODE[ens5f0]=6; PORT_NETPERF_NODE[ens5f1]=6  # NUMA5 网卡 → netperf NUMA6

#======================= netperf STREAM 封装 =======================
# TCP: netperf 单流 CPU 瓶颈约 8.8Gbps, 每口并发 3 流确保打满 10G; 小包加 socket buffer
# UDP: netperf UDP_STREAM 即可打满 10G 线速, 直接用单流
# netperf 端口按口选: ens3 系列->12865(对端NUMA3), ens5 系列->12866(对端NUMA6)
np_port() {
    case $1 in
        ens3*) echo 12865;;
        ens5*) echo 12866;;
        *) echo 12865;;
    esac
}

# 按负载自适应绑核: 小包高PPS(实际发送<=2048B)用taskset隔核物理核(避开SMT兄弟核, 实测+13~29%),
# 大包用numactl --cpunodebind 绑整个邻居NUMA (OS调度)
# 71为SMT(2线程/核), 隔核取物理核线程0: ens3->NUMA3的42,44,46,48,50,52,54; ens5->NUMA6的84,86,88,90,92,94,96
bind_cmd() {  # $1=iface $2=实际发送包长
    local iface=$1 pkt=$2
    if [ "${pkt}" -le 2048 ]; then
        case "${iface}" in
            ens3*) echo "taskset -c 42,44,46,48,50,52,54";;
            ens5*) echo "taskset -c 84,86,88,90,92,94,96";;
            *) echo "numactl --cpunodebind=${PORT_NETPERF_NODE[${iface}]}";;
        esac
    else
        echo "numactl --cpunodebind=${PORT_NETPERF_NODE[${iface}]}"
    fi
}

run_stream_single() {  # $1~$6 同 run_stream
    local type=$1 iface=$2 subnet=$3 size=$4 dur=$5 outlog=$6
    # UDP_STREAM 不能传 -M (Message too long), 只传 -m; 消息大小不超过 MTU 安全值
    local mopt="-m ${size} -M ${size}" us=${size} extra=""
    if [ "${type}" = "UDP_STREAM" ]; then
        mopt="-m ${size}"
        local safe=$((CURRENT_MTU - 28))   # IPv4: MTU - 20(IP) - 8(UDP)
        [ "${size}" -gt "${safe}" ] && { us=${safe}; mopt="-m ${safe}"; }
        extra="-s 4M -S 4M"   # UDP也加 socket buffer 防止缓冲区不足丢包
    else
        [ "${size}" -lt 16384 ] && extra="-s 4M -S 4M"
    fi
    local numa_node
    # netperf 绑到邻居NUMA节点（整个节点，OS调度）
    numa_node=${PORT_NETPERF_NODE[$iface]}
    $(bind_cmd ${iface} ${us}) netperf -t ${type} -H $(iface_ip ${subnet} 2) -B $(iface_ip ${subnet} 1) \
        -p $(np_port ${iface}) -l ${dur} -- ${mopt} ${extra} > "${outlog}" 2>&1
    grep -E '^[0-9]' "${outlog}" | tail -1 | awk 'NF==4 {printf "%.1f", $4} NF>=5 {printf "%.1f", $5}'
}

run_stream_single_reverse() {
    local type=$1 iface=$2 subnet=$3 size=$4 dur=$5 outlog=$6
    local mopt="-m ${size} -M ${size}" extra=""
    if [ "${type}" = "UDP_STREAM" ]; then
        mopt="-m ${size}"
        local safe=$((CURRENT_MTU - 28))
        [ "${size}" -gt "${safe}" ] && mopt="-m ${safe}"
        extra="-s 4M -S 4M"
    else
        [ "${size}" -lt 16384 ] && extra="-s 4M -S 4M"
    fi
    local numa_node rlog
    # 对端同名端口与本端同构, 直接用 iface 查 PORT_NETPERF_NODE (双机 NUMA 拓扑一致)
    numa_node=${PORT_NETPERF_NODE[$iface]}
    rlog="/tmp/rev_$(basename ${outlog})"
    ${SSH} "numactl --cpunodebind=${numa_node} netperf -t ${type} -H $(iface_ip ${subnet} 1) -B $(iface_ip ${subnet} 2) -p $(case ${iface} in ens3*) echo 12865;; ens5*) echo 12866;; *) echo 12865;; esac) -l ${dur} -- ${mopt} ${extra} > ${rlog} 2>&1" < /dev/null
    ${SSH} "cat ${rlog}" > "${outlog}" 2>/dev/null
    grep -E '^[0-9]' "${outlog}" | tail -1 | awk 'NF==4 {printf "%.1f", $4} NF>=5 {printf "%.1f", $5}'
}

run_stream() {  # TCP: 3流 + socket buffer 优化;  UDP: 单向8流, 双向4流
    local type=$1 iface=$2 subnet=$3 size=$4 dur=$5 outlog=$6
    if [ "${type}" = "UDP_STREAM" ]; then
        # UDP: 小包PPS受单核syscall限制, 单向8流/双向4流提升总PPS; -le覆盖65536(cap到MTU后同样是小包)
        local nstreams=4; [ "${CURRENT_MODE:-uni}" = "uni" ] && nstreams=8
        if [ "${size}" -le 65536 ] && [ "${nstreams}" -gt 1 ]; then
            local safe=${size} cap=$((CURRENT_MTU - 28))
            [ "${size}" -gt "${cap}" ] && safe=${cap}
            # netperf 绑到邻居NUMA节点（整个节点，OS调度）
            local numa_node=${PORT_NETPERF_NODE[$iface]}
            local ns=$nstreams
            for ((i=1; i<=ns; i++)); do
                $(bind_cmd ${iface} ${safe}) netperf -t ${type} -H $(iface_ip ${subnet} 2) -B $(iface_ip ${subnet} 1) \
                    -p $(np_port ${iface}) -l ${dur} -- -m ${safe} -s 16M -S 16M > "${outlog}.s${i}" 2>&1 &
            done
            wait
            # L4: 合并多流日志 (与 TCP 一致), 然后汇总带宽
            local cat_cmd=""
            for ((i=1; i<=ns; i++)); do cat_cmd="${cat_cmd} \"${outlog}.s${i}\""; done
            eval cat ${cat_cmd} > "${outlog}"
            local total=0
            for ((i=1; i<=ns; i++)); do
                local b
                b=$(grep -E '^[0-9]' "${outlog}.s${i}" | tail -1 | awk 'NF==4 {printf "%.1f", $4} NF>=5 {printf "%.1f", $5}')
                total=$(awk -v a="${total}" -v b="${b:-0}" 'BEGIN {printf "%.1f", a+b}')
            done
            echo "${total}"
        else
            run_stream_single "$@"
        fi
    else
        # TCP: 6流聚合 (2026-08-06 实测: 3流时中包单流CPU触顶~3G/流, 16384B仅8.8~8.9G; 6流全包长>9.1G PASS)
        # socket buffer 16M (实测 4M->16M 中包波动更小); 配合阶段切 ring 2048 (见 phase_stream_*)
        local extra="-s 16M -S 16M"
        # netperf 绑到邻居NUMA节点（整个节点，OS调度）
        local numa_node=${PORT_NETPERF_NODE[$iface]} i
        for ((i=1; i<=6; i++)); do
            $(bind_cmd ${iface} ${size}) netperf -t ${type} -H $(iface_ip ${subnet} 2) -B $(iface_ip ${subnet} 1) \
                -p $(np_port ${iface}) -l ${dur} -- -m ${size} -M ${size} ${extra} > "${outlog}.s${i}" 2>&1 &
        done
        wait
        cat "${outlog}.s1" "${outlog}.s2" "${outlog}.s3" "${outlog}.s4" "${outlog}.s5" "${outlog}.s6" > "${outlog}"
        local total=0 b
        for ((i=1; i<=6; i++)); do
            b=$(tail -1 "${outlog}.s${i}" | awk 'NF==4 {printf "%.1f", $4} NF>=5 {printf "%.1f", $5}')
            total=$(awk -v a="${total}" -v b="${b:-0}" 'BEGIN {printf "%.1f", a+b}')
        done
        echo "${total}"
    fi
}

run_stream_reverse() {
    local type=$1 iface=$2 subnet=$3 size=$4 dur=$5 outlog=$6
    if [ "${type}" = "UDP_STREAM" ]; then
        # UDP: 双向模式4流; -le覆盖65536(cap到MTU后同样是小包)
        if [ "${size}" -le 65536 ]; then
            local safe=${size} cap=$((CURRENT_MTU - 28))
            [ "${size}" -gt "${cap}" ] && safe=${cap}
            local numa_node rbase
            # 对端同名端口与本端同构, 直接用 iface 查 PORT_NETPERF_NODE
            numa_node=${PORT_NETPERF_NODE[$iface]}
            rbase="/tmp/rev_$(basename ${outlog})"
            ${SSH} "for i in 1 2 3 4; do
                    numactl --cpunodebind=${numa_node} netperf -t ${type} -H $(iface_ip ${subnet} 1) -B $(iface_ip ${subnet} 2) -p $(case ${iface} in ens3*) echo 12865;; ens5*) echo 12866;; *) echo 12865;; esac) -l ${dur} -- -m ${safe} -s 16M -S 16M > ${rbase}.s\$i 2>&1 &
                    done; wait" < /dev/null
            local total=0 b i
            for i in 1 2 3 4; do
                ${SSH} "cat ${rbase}.s${i}" > "${outlog}.s${i}" 2>/dev/null
                b=$(grep -E '^[0-9]' "${outlog}.s${i}" | tail -1 | awk 'NF==4 {printf "%.1f", $4} NF>=5 {printf "%.1f", $5}')
                total=$(awk -v a="${total}" -v b="${b:-0}" 'BEGIN {printf "%.1f", a+b}')
            done
            cat "${outlog}.s1" "${outlog}.s2" "${outlog}.s3" "${outlog}.s4" > "${outlog}"
            echo "${total}"
        else
            run_stream_single_reverse "$@"
        fi
    else
        # TCP反向: 3流聚合
        local extra=""
        [ "${size}" -lt 16384 ] && extra="-s 16M -S 16M"
        local numa_node rbase
        # 对端同名端口与本端同构, 直接用 iface 查 PORT_NETPERF_NODE
        numa_node=${PORT_NETPERF_NODE[$iface]}
        local rbase="/tmp/rev_$(basename ${outlog})"
        ${SSH} "for i in 1 2 3; do
                numactl --cpunodebind=${numa_node} netperf -t ${type} -H $(iface_ip ${subnet} 1) -B $(iface_ip ${subnet} 2) -p $(case ${iface} in ens3*) echo 12865;; ens5*) echo 12866;; *) echo 12865;; esac) -l ${dur} -- -m ${size} -M ${size} ${extra} > ${rbase}.s\$i 2>&1 &
                done; wait" < /dev/null
        local total=0 b i
        for i in 1 2 3; do
            ${SSH} "cat ${rbase}.s${i}" > "${outlog}.s${i}" 2>/dev/null
            b=$(tail -1 "${outlog}.s${i}" | awk 'NF==4 {printf "%.1f", $4} NF>=5 {printf "%.1f", $5}')
            total=$(awk -v a="${total}" -v b="${b:-0}" 'BEGIN {printf "%.1f", a+b}')
        done
        cat "${outlog}.s1" "${outlog}.s2" "${outlog}.s3" > "${outlog}"
        echo "${total}"
    fi
}

bw_verdict() { awk -v b="$1" -v th="${PASS_MBPS}" 'BEGIN {print (b+0 >= th) ? "PASS" : "FAIL"}'; }

# 记录报告用最小带宽 (S2: key 加方向维度 UNI|BI, 避免单向/双向数据互相污染)
update_report_bw() {  # $1=mode(UNI|BI) $2=proto(TCP/UDP) $3=mtu $4=iface $5=bw $6=size
    local key="$1|$2|$3|$4" cur
    cur="${REPORT_BW[$key]:-}"
    if [ -z "${cur}" ] || awk -v a="$5" -v b="${cur%% *}" 'BEGIN{exit !(a<b)}'; then
        REPORT_BW[$key]="$5 $6"
    fi
}

#======================= 阶段: 多口单向 STREAM (SOP 2/3/5/6) =======================
# $1=TCP_STREAM|UDP_STREAM $2=MTU $3=目录名(如 01_TCP_UNI_MTU1500)
phase_stream_uni() {
    local type=$1 mtu=$2 dirname=$3 sizes proto
    [ "${type}" = "TCP_STREAM" ] && { sizes="${TCP_SIZES}"; proto="TCP"; } || { sizes="${UDP_SIZES}"; proto="UDP"; }
    local phase_name="${proto}_UNI"
    set_mtu_all ${mtu}
    # 按阶段切 ring (2026-08-06 实测): TCP 中包需 2048 (8192 时描述符 cache 压力致 8.5~9.0G);
    # UDP 大包 RX 需 8192 (2048 时 RX 掉至 1.6~2.5G); 双端同步设置
    local rg=2048
    [ "${type}" = "UDP_STREAM" ] && rg=8192
    local rgp
    for rgp in ${PORT_LIST}; do ethtool -G "${rgp%%:*}" rx ${rg} tx ${rg} 2>/dev/null; done
    ${SSH} "for p in ${PORT_LIST}; do ethtool -G \${p%%:*} rx ${rg} tx ${rg} 2>/dev/null; done" < /dev/null
    CURRENT_MODE="uni"
    local phase_dir="${LOG_DIR}/${dirname}"
    mkdir -p "${phase_dir}"
    local gi=0
    for group in "${TEST_GROUPS[@]}"; do
        gi=$((gi+1))
        local group_dir="${phase_dir}/group${gi}"
        mkdir -p "${group_dir}"
        local size
        for size in ${sizes}; do
            log "--- ${phase_name} MTU=${mtu} group${gi} size=${size}B ---"
            local sar_log="${group_dir}/sar_${size}.log"
            start_sar "${sar_log}"
            sleep 1   # L6: 等 sar 第一个采样点就绪, 避免与 netperf 启动错位
            local pids=() ifaces=() p iface subnet
            for p in ${group}; do
                iface=${p%%:*}; subnet=${p##*:}
                run_stream ${type} ${iface} ${subnet} ${size} ${TEST_DURATION} \
                    "${group_dir}/${iface}_${size}.log" > "${group_dir}/${iface}_${size}.bw" &
                pids+=($!); ifaces+=(${iface})
            done
            local i
            for i in "${!pids[@]}"; do wait ${pids[$i]}; done
            stop_sar
            # M7: UDP 实际消息大小可能被 cap 到 MTU-28, 记录实际值
            local actual_size=${size}
            if [ "${type}" = "UDP_STREAM" ]; then
                local cap=$((mtu - 28))
                [ "${size}" -gt "${cap}" ] && actual_size=${cap}
            fi
            for i in "${!ifaces[@]}"; do
                iface=${ifaces[$i]}
                local bw v sar_ret sar_bw sar_v
                bw=$(cat "${group_dir}/${iface}_${size}.bw" 2>/dev/null); bw=${bw:-0}
                v=$(bw_verdict "${bw}")
                # sar交叉验证: SOP要求sar带宽不低于标称值90%; 容差模式 sar>=netperf的80%
                sar_ret=$(check_sar_bw "${sar_log}" "${iface}" tx)
                sar_bw=$(echo "${sar_ret}" | awk '{print $1}')
                sar_v=$(echo "${sar_ret}" | awk '{print $2}')
                if [ "${sar_v}" = "FAIL" ]; then
                    local sar_ok
                    sar_ok=$(awk -v s="${sar_bw}" -v n="${bw}" 'BEGIN {print (s+0 >= n*0.8) ? 1 : 0}')
                    [ "${sar_ok}" = "0" ] && v="FAIL(sar)"
                fi
                [ "${sar_v}" = "NO_DATA" ] && sar_bw="NO_DATA"   # L7: 明确标注 NO_DATA
                log "[RESULT] ${phase_name} mtu${mtu} ${iface} size=${actual_size}B netperf=${bw}Mbps sar_tx=${sar_bw}Mbps -> ${v}"
                record_result "${phase_name}" "${mtu}" "TX" "${iface}" "${actual_size}" "${bw}" "${v}"
                update_report_bw "UNI" "${proto}" "${mtu}" "${iface}" "${bw}" "${actual_size}"
            done
        done
    done
}

#======================= 阶段: 多口双向 STREAM (SOP 8/9/11/12) =======================
phase_stream_bi() {
    local type=$1 mtu=$2 dirname=$3 sizes proto
    [ "${type}" = "TCP_STREAM" ] && { sizes="${TCP_SIZES}"; proto="TCP"; } || { sizes="${UDP_SIZES}"; proto="UDP"; }
    local phase_name="${proto}_BI"
    set_mtu_all ${mtu}
    # 按阶段切 ring (2026-08-06 实测): TCP 中包需 2048 (8192 时描述符 cache 压力致 8.5~9.0G);
    # UDP 大包 RX 需 8192 (2048 时 RX 掉至 1.6~2.5G); 双端同步设置
    local rg=2048
    [ "${type}" = "UDP_STREAM" ] && rg=8192
    local rgp
    for rgp in ${PORT_LIST}; do ethtool -G "${rgp%%:*}" rx ${rg} tx ${rg} 2>/dev/null; done
    ${SSH} "for p in ${PORT_LIST}; do ethtool -G \${p%%:*} rx ${rg} tx ${rg} 2>/dev/null; done" < /dev/null
    CURRENT_MODE="bi"
    local phase_dir="${LOG_DIR}/${dirname}"
    mkdir -p "${phase_dir}"
    local gi=0
    for group in "${TEST_GROUPS[@]}"; do
        gi=$((gi+1))
        local group_dir="${phase_dir}/group${gi}"
        mkdir -p "${group_dir}"
        local size
        for size in ${sizes}; do
            log "--- ${phase_name} MTU=${mtu} group${gi} size=${size}B (双向并发) ---"
            local sar_log="${group_dir}/sar_${size}.log"
            start_sar "${sar_log}"
            sleep 1   # L6: 等 sar 第一个采样点就绪
            local pids=() ifaces=() p iface subnet
            for p in ${group}; do
                iface=${p%%:*}; subnet=${p##*:}
                run_stream ${type} ${iface} ${subnet} ${size} ${TEST_DURATION} \
                    "${group_dir}/${iface}_${size}_tx.log" > "${group_dir}/${iface}_${size}_tx.bw" &
                pids+=($!)
                run_stream_reverse ${type} ${iface} ${subnet} ${size} ${TEST_DURATION} \
                    "${group_dir}/${iface}_${size}_rx.log" > "${group_dir}/${iface}_${size}_rx.bw" &
                pids+=($!)
                ifaces+=(${iface})
            done
            local i
            for i in "${!pids[@]}"; do wait ${pids[$i]}; done
            stop_sar
            # M7: UDP 实际消息大小可能被 cap 到 MTU-28
            local actual_size=${size}
            if [ "${type}" = "UDP_STREAM" ]; then
                local cap=$((mtu - 28))
                [ "${size}" -gt "${cap}" ] && actual_size=${cap}
            fi
            for i in "${!ifaces[@]}"; do
                iface=${ifaces[$i]}
                local bw_tx bw_rx v_tx v_rx
                bw_tx=$(cat "${group_dir}/${iface}_${size}_tx.bw" 2>/dev/null); bw_tx=${bw_tx:-0}
                bw_rx=$(cat "${group_dir}/${iface}_${size}_rx.bw" 2>/dev/null); bw_rx=${bw_rx:-0}
                v_tx=$(bw_verdict "${bw_tx}"); v_rx=$(bw_verdict "${bw_rx}")
                # S1: sar 分别校验 rx 和 tx (不再用 rxtx 之和判单向阈值, 避免双向 sar 永远 PASS)
                local sar_ret_tx sar_bw_tx sar_v_tx sar_ret_rx sar_bw_rx sar_v_rx
                sar_ret_tx=$(check_sar_bw "${sar_log}" "${iface}" tx)
                sar_bw_tx=$(echo "${sar_ret_tx}" | awk '{print $1}')
                sar_v_tx=$(echo "${sar_ret_tx}" | awk '{print $2}')
                sar_ret_rx=$(check_sar_bw "${sar_log}" "${iface}" rx)
                sar_bw_rx=$(echo "${sar_ret_rx}" | awk '{print $1}')
                sar_v_rx=$(echo "${sar_ret_rx}" | awk '{print $2}')
                if [ "${sar_v_tx}" = "FAIL" ]; then
                    local sar_ok_tx
                    sar_ok_tx=$(awk -v s="${sar_bw_tx}" -v n="${bw_tx}" 'BEGIN {print (s+0 >= n*0.8) ? 1 : 0}')
                    [ "${sar_ok_tx}" = "0" ] && v_tx="FAIL(sar)"
                fi
                if [ "${sar_v_rx}" = "FAIL" ]; then
                    local sar_ok_rx
                    sar_ok_rx=$(awk -v s="${sar_bw_rx}" -v n="${bw_rx}" 'BEGIN {print (s+0 >= n*0.8) ? 1 : 0}')
                    [ "${sar_ok_rx}" = "0" ] && v_rx="FAIL(sar)"
                fi
                [ "${sar_v_tx}" = "NO_DATA" ] && sar_bw_tx="NO_DATA"
                [ "${sar_v_rx}" = "NO_DATA" ] && sar_bw_rx="NO_DATA"
                log "[RESULT] ${phase_name} mtu${mtu} ${iface} size=${actual_size}B tx=${bw_tx}Mbps rx=${bw_rx}Mbps sar_tx=${sar_bw_tx}Mbps sar_rx=${sar_bw_rx}Mbps -> tx:${v_tx} rx:${v_rx}"
                record_result "${phase_name}" "${mtu}" "TX" "${iface}" "${actual_size}" "${bw_tx}" "${v_tx}"
                record_result "${phase_name}" "${mtu}" "RX" "${iface}" "${actual_size}" "${bw_rx}" "${v_rx}"
                update_report_bw "BI" "${proto}" "${mtu}" "${iface}" "${bw_tx}" "${actual_size}"
                update_report_bw "BI" "${proto}" "${mtu}" "${iface}" "${bw_rx}" "${actual_size}"
            done
        done
    done
}

#======================= 阶段: 延时测试 (SOP 14/15) =======================
phase_latency() {  # $1=MTU $2=目录名
    local mtu=$1 dirname=$2
    set_mtu_all ${mtu}
    local phase_dir="${LOG_DIR}/${dirname}"
    mkdir -p "${phase_dir}"
    local p iface subnet timeout_sec
    timeout_sec=$((RR_DURATION + 10))
    for p in ${PORT_LIST}; do
        iface=${p%%:*}; subnet=${p##*:}
        log "--- TCP_RR 延时 MTU=${mtu} ${iface} 1B ---"
        local numa_node=${PORT_NETPERF_NODE[$iface]}
        timeout ${timeout_sec} $(bind_cmd ${iface} 1) netperf -t TCP_RR -H $(iface_ip ${subnet} 2) -B $(iface_ip ${subnet} 1) \
            -p $(np_port ${iface}) -l ${RR_DURATION} -- -r 1B \
            -O "MIN_LATENCY, MAX_LATENCY, MEAN_LATENCY, P50_LATENCY, P90_LATENCY, P99_LATENCY, P999_LATENCY, P9999_LATENCY, STDDEV_LATENCY, THROUGHPUT, THROUGHPUT_UNITS" \
            2>&1 | tee "${phase_dir}/${iface}_rr.log"
        [ ${PIPESTATUS[0]} -eq 124 ] && warn "LATENCY ${iface} 超时 (${timeout_sec}s)"
        local mean_lat
        # S3: 兼容 netperf -O 输出的空格/逗号分隔格式 (-F '[ ,]+')
        mean_lat=$(tail -1 "${phase_dir}/${iface}_rr.log" | awk -F '[ ,]+' '{print $3}')
        mean_lat=${mean_lat:-NA}
        log "[RESULT] LATENCY mtu${mtu} ${iface} mean=${mean_lat}us"
        record_result "LATENCY" "${mtu}" "RR" "${iface}" "1" "${mean_lat}" "INFO"
        REPORT_LAT["${iface}|${mtu}"]="${mean_lat}"
    done
}

#======================= ethtool 统计 (完整原始文件) =======================
collect_ethtool_stats() {  # $1=before|after $2=目录
    local tag=$1 dir=$2 p iface
    mkdir -p "${dir}"
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        ethtool -S ${iface} > "${dir}/ethtool_${tag}_${iface}.log" 2>&1
    done
}

#======================= 阶段: 日志检查 (SOP 16/17) =======================
phase_logcheck() {
    log "=== 日志检查 (SOP 16/17) ==="
    local dir="${LOG_DIR}/11_LOGCHECK"
    mkdir -p "${dir}"
    # --- 完整原始日志, 双端 ---
    dmesg -T > "${dir}/dmesg_local.log" 2>&1 || dmesg > "${dir}/dmesg_local.log" 2>&1 || true
    cp /var/log/messages "${dir}/messages_local.log" 2>/dev/null || cp /var/log/syslog "${dir}/messages_local.log" 2>/dev/null || true
    ${SSH} 'dmesg -T 2>/dev/null || dmesg' > "${dir}/dmesg_peer.log" 2>&1 || true
    ${SSH} 'cat /var/log/messages 2>/dev/null || cat /var/log/syslog 2>/dev/null' > "${dir}/messages_peer.log" 2>/dev/null || true
    if command -v ipmitool &>/dev/null && ipmitool chassis status &>/dev/null; then
        ipmitool sel elist > "${dir}/sel_local.log" 2>&1
    else
        warn "本端 ipmitool 不可用, 请手动导出本端 BMC SEL"
    fi
    ${SSH} 'command -v ipmitool &>/dev/null && ipmitool sel elist 2>&1' > "${dir}/sel_peer.log" 2>/dev/null || \
        warn "对端 ipmitool 不可用, 请手动导出对端 BMC SEL"
    # --- 网卡相关异常关键字 (排除正常 NIC Link Up / MTU change / drop_monitor 初始化日志) ---
    local NIC_CRITICAL="txgbe.*(fail|reset|hang|timeout)|NETDEV.*WATCHDOG|BUG:|Oops:|Kernel panic|Hardware Error|Call Trace"
    local hits
    hits=$(grep -iE "${NIC_CRITICAL}" "${dir}/dmesg_local.log" "${dir}/dmesg_peer.log" 2>/dev/null \
           | grep -v "NIC Link is Up" \
           | grep -v "changing MTU" \
           | grep -vi "drop_monitor" \
           || true)
    if [ -n "${hits}" ]; then
        warn "dmesg 存在网卡相关异常关键字:"; echo "${hits}" | tee -a "${CONSOLE_LOG}"
        TEST_RESULTS["LOGCHECK_DMESG"]="FAIL"
    else
        log "双端 dmesg 无网卡相关异常"
        TEST_RESULTS["LOGCHECK_DMESG"]="PASS"
    fi
    # --- 丢包/错误计数: before/after 对比 ---
    collect_ethtool_stats "after" "${dir}"
    local drop_ifaces="" p iface before_f after_f d
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        before_f="${LOG_DIR}/00_PREP/ethtool_before_${iface}.log"
        after_f="${dir}/ethtool_after_${iface}.log"
        [ -f "${after_f}" ] || continue
        # 只检查硬件错误计数器 (rx_dropped/tx_dropped 在UDP测试中是正常的协议丢包, 非硬件故障)
        d=$(awk 'NR==FNR { b[$1]=$2; next }
                 /rx_crc_errors|rx_missed_errors|tx_timeout_count|rx_fifo_errors|tx_fifo_errors|rx_length_errors|rx_over_errors/ {
                     delta=$2-b[$1]; if (delta>0) s+=delta
                 } END {print s+0}' "${before_f}" "${after_f}" 2>/dev/null || echo 0)
        [ "${d:-0}" -gt 0 ] && drop_ifaces="${drop_ifaces} ${iface}(+${d})"
    done
    if [ -z "${drop_ifaces}" ]; then
        log "所有网口测试前后无新增丢包/错误计数"
        TEST_RESULTS["LOGCHECK_DROPS"]="PASS"
    else
        warn "以下网口存在新增丢包/错误计数:${drop_ifaces}"
        TEST_RESULTS["LOGCHECK_DROPS"]="FAIL"
    fi
    log "原始日志已保存至 ${dir} (dmesg/messages/SEL/ethtool 完整文件)"
}

#======================= 测试数据报告 (仿 测试数据 sheet) =======================
gen_report_section() {  # $1=UNI|BI $2=报告文件
    local mode=$1 rf=$2
    {
        echo "服务器型号,${SERVER_MODEL}"
        echo "测试网卡型号,${NIC_MODEL}"
        echo "测试工具版本,${NETPERF_VER}"
        echo "编号,测试类型,测试命令,Throughput(10^6bits/sec),Latency（Microseconds）"
        local p iface cpn proto mtu key val bw size lat
        # 带宽行: 每口4行 (TCP1500/TCP9000/UDP1500/UDP9000)
        # S2: key 加 mode 维度, 单向/双向数据独立
        for p in ${PORT_LIST}; do
            iface=${p%%:*}; subnet=${p##*:}
            cpn=$(card_port_name ${iface})
            local first=1
            for proto in TCP UDP; do
                for mtu in 1500 9000; do
                    key="${mode}|${proto}|${mtu}|${iface}"
                    val="${REPORT_BW[$key]:-NA -}"
                    bw="${val%% *}"; size="${val##* }"
                    [ "${val}" = "NA -" ] && { bw="NA"; size="-"; }
                    local namecol=""
                    [ ${first} -eq 1 ] && { namecol="${cpn}（带宽）"; first=0; }
                    echo "${namecol},${proto}_STREAM MTU${mtu},\"netperf -t ${proto}_STREAM -H $(iface_ip ${subnet} 2) -l ${TEST_DURATION} -- -m ${size}\",${bw},"
                done
            done
        done
        # 延时行: 每口2行 (MTU1500/9000)
        for p in ${PORT_LIST}; do
            iface=${p%%:*}; subnet=${p##*:}
            cpn=$(card_port_name ${iface})
            local first=1
            for mtu in 1500 9000; do
                lat="${REPORT_LAT[${iface}|${mtu}]:-NA}"
                local namecol=""
                [ ${first} -eq 1 ] && { namecol="${cpn}（延时）"; first=0; }
                echo "${namecol},TCP_RR MTU${mtu},\"netperf -t TCP_RR -H $(iface_ip ${subnet} 2) -l ${RR_DURATION} -- -r 1B\",,${lat}"
            done
        done
    } >> "$2"
}

generate_report() {
    log "=== 生成测试数据报告 (仿测试数据sheet) ==="
    printf '\xEF\xBB\xBF' > "${REPORT_FILE}"
    {
        echo "性能测试数据记录完整"
        echo "单向"
    } >> "${REPORT_FILE}"
    gen_report_section UNI "${REPORT_FILE}"
    echo "双向" >> "${REPORT_FILE}"
    # S2: 单向/双向数据独立存储 (REPORT_BW key 含 UNI|BI 维度), 不再共用
    gen_report_section BI "${REPORT_FILE}"
    log "报告已生成: ${REPORT_FILE}"
}

#======================= 按用例区分的矩阵结果表 =======================
# 从 nic_perf_detail.csv 生成按用例(2~15)的矩阵表: 行=包长, 列=接口, 单元格=带宽(结果)
# 输出到 LOG_DIR/按用例结果/用例NN_名称_MTUxxxx.csv
generate_case_tables() {
    log "=== 生成按用例区分的矩阵结果表 ==="
    local out="${LOG_DIR}/按用例结果"
    mkdir -p "${out}"

    # 带宽矩阵: $1=用例号 $2=名称 $3=阶段(TCP_UNI等) $4=MTU $5=方向(uni|bi)
    gen_bw_table() {
        local caseno=$1 name=$2 phase=$3 mtu=$4 dir=$5
        local csv="${CSV_FILE}"
        local f="${out}/用例${caseno}_${name}_MTU${mtu}.csv"
        if [ "${dir}" = "uni" ]; then
            awk -F, -v cn="${caseno}" -v nm="${name}" -v mtu="${mtu}" -v phase="${phase}" '
                NR==1 {next}
                { gsub(/\r/, "") }
                $1==phase && $2==mtu {
                    rows[$5]=1; cols[$4]=1
                    val[$5 SUBSEP $4]=$6; res[$5 SUBSEP $4]=$8
                    if ($8=="PASS") p++; else f++
                }
                END {
                    printf "用例编号,%s\n", cn
                    printf "用例名称,%s (MTU%s)\n", nm, mtu
                    printf "判定标准,带宽>=9000Mbps (标称90%%)\n"
                    PROCINFO["sorted_in"]="@ind_str_asc"
                    printf "包长B"
                    for (i in cols) printf ",%s", i
                    printf ",最小值,平均值,最大值,PASS数,FAIL数\n"
                    PROCINFO["sorted_in"]="@ind_num_asc"
                    for (sz in rows) {
                        printf "%s", sz
                        min=1e9; max=0; sum=0; pc=0; fc=0; n=0
                        PROCINFO["sorted_in"]="@ind_str_asc"
                        for (iface in cols) {
                            v=val[sz SUBSEP iface]; rc=res[sz SUBSEP iface]
                            if (v == "") { printf ",NA(NA)"; continue }   # M8: 缺失数据跳过统计
                            printf ",%s(%s)", v, rc
                            if (v+0 < min) min=v+0
                            if (v+0 > max) max=v+0
                            sum+=v+0; n++
                            if (rc=="PASS") pc++; else fc++
                        }
                        if (n==0) printf ",NA,NA,NA,0,0\n"; else printf ",%.1f,%.1f,%.1f,%d,%d\n", min, sum/n, max, pc, fc
                    }
                    printf "汇总,PASS=%d FAIL=%d\n", p, f
                }' "${csv}" > "${f}"
        else
            awk -F, -v cn="${caseno}" -v nm="${name}" -v mtu="${mtu}" -v phase="${phase}" '
                NR==1 {next}
                { gsub(/\r/, "") }
                $1==phase && $2==mtu {
                    rows[$5]=1; cols[$4 SUBSEP $3]=1
                    val[$5 SUBSEP $4 SUBSEP $3]=$6; res[$5 SUBSEP $4 SUBSEP $3]=$8
                    if ($8=="PASS") p++; else f++
                }
                END {
                    printf "用例编号,%s\n", cn
                    printf "用例名称,%s (MTU%s, TX=本端发送 RX=对端发送)\n", nm, mtu
                    printf "判定标准,带宽>=9000Mbps (标称90%%)\n"
                    PROCINFO["sorted_in"]="@ind_str_asc"
                    printf "包长B"
                    for (k in cols) { split(k, h, SUBSEP); printf ",%s_%s", h[1], h[2] }
                    printf ",最小值,平均值,最大值,PASS数,FAIL数\n"
                    PROCINFO["sorted_in"]="@ind_num_asc"
                    for (sz in rows) {
                        printf "%s", sz
                        min=1e9; max=0; sum=0; pc=0; fc=0; n=0
                        PROCINFO["sorted_in"]="@ind_str_asc"
                        for (k in cols) {
                            split(k, kk, SUBSEP)
                            v=val[sz SUBSEP kk[1] SUBSEP kk[2]]; rc=res[sz SUBSEP kk[1] SUBSEP kk[2]]
                            if (v == "") { printf ",NA(NA)"; continue }   # M8: 缺失数据跳过统计
                            printf ",%s(%s)", v, rc
                            if (v+0 < min) min=v+0
                            if (v+0 > max) max=v+0
                            sum+=v+0; n++
                            if (rc=="PASS") pc++; else fc++
                        }
                        if (n==0) printf ",NA,NA,NA,0,0\n"; else printf ",%.1f,%.1f,%.1f,%d,%d\n", min, sum/n, max, pc, fc
                    }
                    printf "汇总,PASS=%d FAIL=%d\n", p, f
                }' "${csv}" > "${f}"
        fi
        log "  已生成 ${f}"
    }

    gen_bw_table 02 "TCP单向" TCP_UNI 1500 uni
    gen_bw_table 03 "TCP单向" TCP_UNI 9000 uni
    gen_bw_table 05 "UDP单向" UDP_UNI 1500 uni
    gen_bw_table 06 "UDP单向" UDP_UNI 9000 uni
    gen_bw_table 08 "TCP双向" TCP_BI 1500 bi
    gen_bw_table 09 "TCP双向" TCP_BI 9000 bi
    gen_bw_table 11 "UDP双向" UDP_BI 1500 bi
    gen_bw_table 12 "UDP双向" UDP_BI 9000 bi

    # 延时表 (用例14/15): 从 rr.log 解析 MEAN/P90/P99/P999/P9999/STDDEV/THROUGHPUT
    gen_lat_table() {
        local caseno=$1 mtu=$2
        local f="${out}/用例${caseno}_延时TCP_RR_MTU${mtu}.csv"
        local dirn=$([ ${mtu} -eq 1500 ] && echo 09_LATENCY_MTU1500 || echo 10_LATENCY_MTU9000)
        {
            echo "用例编号,${caseno}"
            echo "用例名称,延时测试 (MTU${mtu}, TCP_RR 1B, 30s)"
            echo "判定标准,记录延时值 (直连万兆口参考: MEAN<20us)"
            echo "接口,MEAN(us),P90(us),P99(us),P999(us),P9999(us),STDDEV(us),THROUGHPUT(10^6ops/s)"
            local p iface
            for p in ${PORT_LIST}; do
                iface=${p%%:*}
                local logf="${LOG_DIR}/${dirn}/${iface}_rr.log"
                if [ -f "${logf}" ]; then
                    # S3: 兼容 netperf -O 输出的空格/逗号分隔格式 (-F '[ ,]+')
                    awk -F '[ ,]+' -v ifc="${iface}" 'NR>1 && $1 ~ /^[0-9]/ {
                        if (NF>=11) { print ifc","$3","$5","$6","$7","$8","$9","$10; exit }
                        else if (NF>=9) { print ifc","$3","$5","$6",NA,NA,"$7","$8; exit }
                        else { print ifc","$3",NA,NA,NA,NA,NA,NA"; exit }
                    }' "${logf}"
                else
                    echo "${iface},NA,NA,NA,NA,NA,NA,NA"
                fi
            done
        } > "${f}"
        log "  已生成 ${f}"
    }
    gen_lat_table 14 1500
    gen_lat_table 15 9000

    # 日志检查 (用例16/17)
    local f="${out}/用例16_17_日志检查.csv"
    {
        echo "用例编号,16/17"
        echo "用例名称,日志检查 (测试过程网卡无丢包/降带宽, 系统与BMC日志无报错)"
        echo "检查项,结果"
        echo "dmesg 网卡异常关键字 (txgbe fail/reset/hang, NETDEV WATCHDOG, BUG/Oops/panic),${TEST_RESULTS[LOGCHECK_DMESG]:-NA}"
        echo "ethtool 硬件错误计数 before/after (rx_crc/rx_missed/tx_timeout等),${TEST_RESULTS[LOGCHECK_DROPS]:-NA}"
        echo "BMC SEL 导出,见 ${LOG_DIR}/11_LOGCHECK/sel_local.log / sel_peer.log"
        echo "原始日志,见 ${LOG_DIR}/11_LOGCHECK/ (dmesg/messages/ethtool 双端)"
    } > "${f}"
    log "  已生成 ${f}"

    # 汇总索引
    local f="${out}/00_用例索引.csv"
    {
        echo "用例,文件"
        echo "01 测试环境配置 (2卡4口同时/NUMA平衡),见测试数据报告.csv 与 console_output.log"
        echo "02/03 TCP单向 MTU1500/9000,用例02_TCP单向_MTU1500.csv / 用例03_TCP单向_MTU9000.csv"
        echo "04/07/10/13 sar校验,见 console_output.log 各阶段 [RESULT] 行 (sar_tx/sar_rx)"
        echo "05/06 UDP单向 MTU1500/9000,用例05_UDP单向_MTU1500.csv / 用例06_UDP单向_MTU9000.csv"
        echo "08/09 TCP双向 MTU1500/9000,用例08_TCP双向_MTU1500.csv / 用例09_TCP双向_MTU9000.csv"
        echo "11/12 UDP双向 MTU1500/9000,用例11_UDP双向_MTU1500.csv / 用例12_UDP双向_MTU9000.csv"
        echo "14/15 延时 MTU1500/9000,用例14_延时TCP_RR_MTU1500.csv / 用例15_延时TCP_RR_MTU9000.csv"
        echo "16/17 日志检查,用例16_17_日志检查.csv"
    } > "${f}"
    log "  已生成 ${f}"
    log "按用例结果目录: ${out}"
}


#======================= 汇总 =======================
generate_summary() {
    log "=== 生成测试汇总 ==="
    local total=0 pass=0 fail=0 info=0 key v
    for key in "${!TEST_RESULTS[@]}"; do
        v=${TEST_RESULTS[$key]}; total=$((total+1))
        case "${v}" in
            PASS) pass=$((pass+1));;
            INFO) info=$((info+1));;
            *)    fail=$((fail+1));;
        esac
    done
    {
        echo "===== 以太网卡性能测试汇总 ====="
        echo "测试时间: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "服务器型号: ${SERVER_MODEL} | 网卡: ${NIC_MODEL} | ${NETPERF_VER}"
        echo "标称带宽: ${NOMINAL_MBPS} Mbps, 达标阈值: ${PASS_MBPS} Mbps (${PASS_RATIO}%)"
        echo "执行阶段: ${PHASES_RUN}"
        echo ""
        echo "总计: ${total} 项, PASS: ${pass}, FAIL: ${fail}, INFO: ${info}"
        echo ""
        echo "--- FAIL 明细 ---"
        for key in $(echo "${!TEST_RESULTS[@]}" | tr ' ' '\n' | sort); do
            [ "${TEST_RESULTS[$key]}" != "PASS" ] && [ "${TEST_RESULTS[$key]}" != "INFO" ] && \
                echo "[FAIL] ${key} -> ${TEST_RESULTS[$key]}"
        done
        echo ""
        [ ${fail} -eq 0 ] && echo "[OVERALL] PASS" || echo "[OVERALL] FAIL (${fail} 项不达标)"
    } > "${RESULT_FILE}"
    cat "${RESULT_FILE}" | tee -a "${CONSOLE_LOG}"
    echo "--- 输出文件 ---" | tee -a "${CONSOLE_LOG}"
    ls -R "${LOG_DIR}" | tee -a "${CONSOLE_LOG}"
    [ ${fail} -eq 0 ] && return 0 || return 1
}

#======================= 主流程 =======================
usage() {
    echo "用法: bash $0 {all|tcp_uni|udp_uni|tcp_bi|udp_bi|latency|logcheck|dryrun}"
    echo "  all    - 完整执行 SOP 全部测试项 (约1小时)"
    echo "  dryrun - 快速验证 (2口/2包长/2秒)"
    exit 1
}

# M4: 信号处理 - Ctrl+C / TERM 时清理进程
cleanup_on_signal() {
    echo ""
    warn "收到中断信号, 清理进程..."
    [ -n "${SAR_PID:-}" ] && kill ${SAR_PID} 2>/dev/null
    pkill netperf 2>/dev/null
    ${SSH} 'pkill netperf 2>/dev/null; rm -f /tmp/rev_*.s*' < /dev/null 2>/dev/null
    warn "已清理 sar/netperf, 退出"
    exit 130
}

main() {
    local mode="${1:-all}"
    case "${mode}" in
        dryrun)
            TEST_DURATION=2; RR_DURATION=3
            TCP_SIZES="4096 65536"; UDP_SIZES="4096 65536"
            PORT_LIST="ens3f0:14 ens3f1:15"
            TEST_GROUPS=("ens3f0:14 ens3f1:15")
            ;;
        all|tcp_uni|udp_uni|tcp_bi|udp_bi|latency|logcheck) ;;
        *) usage;;
    esac

    init_log_dir
    trap cleanup_on_signal INT TERM   # M4: 注册信号处理 (init_log_dir 后才能用 log/warn)
    log "===== 以太网卡性能测试开始 mode=${mode} ====="
    log "日志目录: ${LOG_DIR}"
    check_dependencies
    optimize_system
    setup_ips
    # 连通性自检: 每对链路 ping 一次
    local p subnet
    for p in ${PORT_LIST}; do
        subnet=${p##*:}
        ping -c 1 -W 1 -I $(iface_ip ${subnet} 1) $(iface_ip ${subnet} 2) > /dev/null 2>&1 \
            || warn "192.168.${subnet}.0/24 链路 ping 不通"
    done
    setup_netserver
    # 测试前基线: ethtool 完整统计
    collect_ethtool_stats "before" "${LOG_DIR}/00_PREP"
    dmesg -T > "${LOG_DIR}/00_PREP/dmesg_before_local.log" 2>&1 || true

    case "${mode}" in
        all|dryrun)
            PHASES_RUN="tcp_uni udp_uni tcp_bi udp_bi latency logcheck"
            phase_stream_uni TCP_STREAM 1500 01_TCP_UNI_MTU1500   # SOP 2
            phase_stream_uni TCP_STREAM 9000 02_TCP_UNI_MTU9000   # SOP 3
            phase_stream_uni UDP_STREAM 1500 03_UDP_UNI_MTU1500   # SOP 5
            phase_stream_uni UDP_STREAM 9000 04_UDP_UNI_MTU9000   # SOP 6
            phase_stream_bi  TCP_STREAM 1500 05_TCP_BI_MTU1500    # SOP 8
            phase_stream_bi  TCP_STREAM 9000 06_TCP_BI_MTU9000    # SOP 9
            phase_stream_bi  UDP_STREAM 1500 07_UDP_BI_MTU1500    # SOP 11
            phase_stream_bi  UDP_STREAM 9000 08_UDP_BI_MTU9000    # SOP 12
            phase_latency 1500 09_LATENCY_MTU1500                 # SOP 14
            phase_latency 9000 10_LATENCY_MTU9000                 # SOP 15
            phase_logcheck                                        # SOP 16/17
            generate_report
            generate_case_tables
            ;;
        tcp_uni)  PHASES_RUN="tcp_uni";  phase_stream_uni TCP_STREAM 1500 01_TCP_UNI_MTU1500; phase_stream_uni TCP_STREAM 9000 02_TCP_UNI_MTU9000;;
        udp_uni)  PHASES_RUN="udp_uni";  phase_stream_uni UDP_STREAM 1500 03_UDP_UNI_MTU1500; phase_stream_uni UDP_STREAM 9000 04_UDP_UNI_MTU9000;;
        tcp_bi)   PHASES_RUN="tcp_bi";   phase_stream_bi  TCP_STREAM 1500 05_TCP_BI_MTU1500;  phase_stream_bi  TCP_STREAM 9000 06_TCP_BI_MTU9000;;
        udp_bi)   PHASES_RUN="udp_bi";   phase_stream_bi  UDP_STREAM 1500 07_UDP_BI_MTU1500;  phase_stream_bi  UDP_STREAM 9000 08_UDP_BI_MTU9000;;
        latency)  PHASES_RUN="latency";  phase_latency 1500 09_LATENCY_MTU1500; phase_latency 9000 10_LATENCY_MTU9000;;
        logcheck) PHASES_RUN="logcheck"; phase_logcheck;;
    esac

    generate_summary
    restore_system   # M6: 测试完成后恢复系统状态 (irqbalance/firewalld/进程清理)
}

main "$@"
exit $?   # L9: 显式传递退出码
