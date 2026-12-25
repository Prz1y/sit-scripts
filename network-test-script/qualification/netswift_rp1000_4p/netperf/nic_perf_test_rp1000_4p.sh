#!/bin/bash
# RP1000 10GbE four-port performance runner adapted for asymmetric peer interface names.
# Client host: 10.8.149.85; peer host: 10.8.149.176. Runtime settings are in rp1000_4p.conf.
# Usage: bash nic_perf_test_rp1000_4p.sh {auto|smoke|all|probe|tcp_uni|udp_uni|tcp_bi|udp_bi|latency|logcheck}

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NIC_PERF_CONFIG="${NIC_PERF_CONFIG:-${SCRIPT_DIR}/rp1000_4p.conf}"
[ -r "${NIC_PERF_CONFIG}" ] || { echo "配置文件不存在: ${NIC_PERF_CONFIG}" >&2; exit 2; }
. "${NIC_PERF_CONFIG}"
declare -A PORT_RPS_CPUS PORT_NETSERVER_NODE PEER_PORT_NETSERVER_NODE UDP_STREAMS_BY_SIZE TCP_BI_STREAMS_BY_MTU UDP_TARGET_MBPS_BY_SIZE QDISC_STRICT_UDP_BY_SIZE UDP_BURST_BYTES_BY_SIZE
declare -A PEER_IFACE_OF CARD_PORT_LABEL
: "${SSHPASS:?请通过环境变量提供对端 SSH 密码}"
SSH="sshpass -e ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10 root@${PEER_IP}"
export PATH="${NETPERF_BIN_DIR}:${PATH}"

TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
LOG_DIR="${LOG_ROOT}/nic_perf_logs_${TIMESTAMP}"
REMOTE_RUN_DIR="${REMOTE_LOG_ROOT}/nic_perf_logs_${TIMESTAMP}"
SERVER_PIDS_FILE="${LOG_DIR}/00_PREP/netserver.pids"
REMOTE_SERVER_PIDS_FILE="${REMOTE_RUN_DIR}/00_PREP/netserver.pids"
CONSOLE_LOG=""
RESULT_FILE=""
CSV_FILE=""
REPORT_FILE=""
PASS_MBPS=$(( NOMINAL_MBPS * PASS_RATIO / 100 ))
PASS_KBPS=$(( PASS_MBPS * 1000000 / 8192 ))
declare -A TEST_RESULTS
declare -A REPORT_BW
declare -A REPORT_LAT
PHASES_RUN=""
SERVER_MODEL=""
NIC_MODEL=""
NETPERF_VER=""
RESTORE_ARMED=0
CURRENT_MTU=1500
CURRENT_MODE="uni"

log()  { local m="[$(date '+%Y-%m-%d %H:%M:%S')] $*"; if [ -n "${CONSOLE_LOG}" ]; then echo "${m}" | tee -a "${CONSOLE_LOG}"; else echo "${m}"; fi; }
warn() { log "[WARN] $*"; }
err()  { log "[ERROR] $*"; }

peer_iface() {
    local p="${PEER_IFACE_OF[$1]:-}"
    [ -n "${p}" ] || { echo "NO_PEER_IFACE_FOR_$1" >&2; return 2; }
    echo "${p}"
}

card_port_name() {
    echo "${CARD_PORT_LABEL[$1]:-$1}"
}

init_log_dir() {
    mkdir -p "${LOG_DIR}/configuration"
    cp "${SCRIPT_DIR}/nic_perf_test_rp1000_4p.sh" "${SCRIPT_DIR}/cx6_stream_worker.py" "${NIC_PERF_CONFIG}" "${LOG_DIR}/configuration/"
    sha256sum "${LOG_DIR}"/configuration/* > "${LOG_DIR}/configuration/SHA256SUMS.txt"
    CONSOLE_LOG="${LOG_DIR}/console_output.log"
    RESULT_FILE="${LOG_DIR}/result_summary.log"
    CSV_FILE="${LOG_DIR}/nic_perf_detail.csv"
    REPORT_FILE="${LOG_DIR}/测试数据报告.csv"
    printf '\xEF\xBB\xBF' > "${CSV_FILE}"
    echo "阶段,MTU,方向,接口,包长B,带宽Mbps,阈值Mbps,结果" >> "${CSV_FILE}"
}

record_result() {
    TEST_RESULTS["$1_$2_$3_$4_$5"]="$7"
    echo "$1,$2,$3,$4,$5,$6,${PASS_MBPS},$7" >> "${CSV_FILE}"
}

iface_ip() {
    case "$2" in
        1) echo "192.168.$1.${LOCAL_IP_SUFFIX}";;
        2) echo "192.168.$1.${PEER_IP_SUFFIX}";;
        *) return 2;;
    esac
}

check_dependencies() {
    log "=== 检查依赖 ==="
    local missing=0 tool
    for tool in netperf netserver numactl sar sshpass awk dmidecode ethtool python3 tc nft; do
        command -v "${tool}" &>/dev/null || { err "本端缺少工具: ${tool}"; missing=1; }
    done
    ${SSH} 'true' < /dev/null 2>/dev/null || { err "无法 SSH 到对端 ${PEER_IP}"; exit 1; }
    ${SSH} "test -x '${NETPERF_BIN_DIR}/netserver' && test -x '${NETPERF_BIN_DIR}/netperf' && test -x '${UDP_NETPERF_BIN_DIR}/netperf'" < /dev/null 2>/dev/null || { err "对端缺少 netperf/netserver"; missing=1; }
    ${SSH} 'command -v numactl &>/dev/null && command -v sar &>/dev/null && command -v ethtool &>/dev/null && command -v tc &>/dev/null' < /dev/null 2>/dev/null || { err "对端缺少基础工具"; missing=1; }
    local p iface
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        ip link show "${iface}" &>/dev/null || { err "本端接口 ${iface} 不存在"; missing=1; }
    done
    ${SSH} "for p in ${REMOTE_PORT_LIST}; do ip link show \${p%%:*} &>/dev/null || { echo MISSING_\${p%%:*}; exit 1; }; done" < /dev/null 2>/dev/null || { err "对端缺少测试接口"; missing=1; }
    [ "${missing}" -eq 1 ] && { err "依赖缺失, 退出"; exit 1; }
    local local_sn
    local_sn=$(cat /sys/class/dmi/id/product_serial 2>/dev/null)
    [ "${local_sn}" = "${EXPECTED_LOCAL_SERIAL}" ] || { err "本端序列号不匹配: ${local_sn}"; exit 2; }
    ${SSH} "test \$(cat /sys/class/dmi/id/product_serial) = ${EXPECTED_PEER_SERIAL}" || { err "对端序列号不匹配"; exit 2; }
    SERVER_MODEL=$(dmidecode -s system-product-name 2>/dev/null | head -1)
    NIC_MODEL=$(lspci | grep -iE 'wangxun|rp1000|10GbE' | head -1 | sed 's/.*: //' )
    NETPERF_VER=$("${NETPERF_BIN_DIR}/netperf" -V 2>&1 | head -1)
    log "服务器型号: ${SERVER_MODEL} | 网卡: ${NIC_MODEL} | ${NETPERF_VER}"
}

save_system_state() {
    local state_dir="${LOG_DIR}/00_PREP"
    mkdir -p "${state_dir}"
    local sf="${state_dir}/sys_state_before.txt"
    {
        echo "=== irqbalance ==="
        systemctl is-active irqbalance 2>/dev/null || true
        echo "=== firewalld ==="
        systemctl is-active firewalld 2>/dev/null || true
        echo "=== sysctl ==="
        sysctl net.core.rmem_max net.core.wmem_max net.core.rmem_default net.core.wmem_default \
               net.ipv4.tcp_rmem net.ipv4.tcp_wmem net.core.netdev_max_backlog net.core.somaxconn \
               net.ipv4.udp_rmem_min net.ipv4.udp_wmem_min net.ipv4.ip_no_pmtu_disc 2>/dev/null || true
    } > "${sf}" 2>&1
    local p iface
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        {
            echo "=== ${iface} ring ==="
            ethtool -g "${iface}" 2>/dev/null
            echo "=== ${iface} features ==="
            ethtool -k "${iface}" 2>/dev/null | grep -E 'generic-receive-offload|tcp-segmentation-offload|generic-segmentation-offload|ntuple'
            echo "=== ${iface} coalesce ==="
            ethtool -c "${iface}" 2>/dev/null
            echo "=== ${iface} udp4 hash ==="
            ethtool -n "${iface}" rx-flow-hash udp4 2>/dev/null || true
        } > "${state_dir}/nic_state_before_${iface}.txt" 2>&1
    done
    log "系统原始状态已保存至 ${state_dir}/"
}

save_cx6_state() {
    local prep="${LOG_DIR}/00_PREP" p iface irq_file irq zone
    mkdir -p "${prep}" "${REMOTE_RUN_DIR}/00_PREP"
    printf 'iface|mtu\n' > "${prep}/mtu_before.tsv"
    printf 'iface|irq|original|applied\n' > "${prep}/irq_before.tsv"
    printf 'iface|rx|tx\n' > "${prep}/ring_before.tsv"
    printf 'iface|zone\n' > "${prep}/firewall_zone_before.tsv"
    printf 'iface|adaptive_rx|rx_usecs\n' > "${prep}/coalesce_before.tsv"
    printf 'iface|udp4_hash\n' > "${prep}/udp4_hash_before.tsv"
    printf 'iface|ntuple\n' > "${prep}/ntuple_before.tsv"
    systemctl is-active irqbalance > "${prep}/irqbalance_before.txt" 2>&1 || true
    sysctl -n net.ipv4.ip_no_pmtu_disc > "${prep}/ip_no_pmtu_disc_before.txt" 2>&1 || true
    printf 'key|value\n' > "${prep}/sysctl_before.tsv"
    local sysctl_key
    for sysctl_key in net.core.rmem_max net.core.wmem_max net.core.rmem_default net.core.wmem_default net.ipv4.tcp_rmem net.ipv4.tcp_wmem net.core.netdev_max_backlog net.core.somaxconn net.ipv4.udp_rmem_min net.ipv4.udp_wmem_min net.ipv4.ip_no_pmtu_disc net.ipv4.ipfrag_high_thresh net.ipv4.ipfrag_low_thresh net.ipv4.ipfrag_max_dist net.ipv4.ipfrag_time net.core.netdev_budget net.core.netdev_budget_usecs; do
        printf '%s|%s\n' "${sysctl_key}" "$(sysctl -n "${sysctl_key}")" >> "${prep}/sysctl_before.tsv"
    done
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        ring=$(ethtool -g "${iface}" 2>/dev/null | awk '/Current hardware settings:/ {current=1; next} current && $1=="RX:" {rx=$2} current && $1=="TX:" {tx=$2} END {if (rx!="" && tx!="") printf "%s|%s",rx,tx}')
        [ -n "${ring}" ] || { err "读取 ${iface} ring 失败"; return 1; }
        printf '%s|%s\n' "${iface}" "${ring}" >> "${prep}/ring_before.tsv"
        printf '%s|%s\n' "${iface}" "$(cat "/sys/class/net/${iface}/mtu")" >> "${prep}/mtu_before.tsv"
        co=$(ethtool -c "${iface}" 2>/dev/null | awk '/Adaptive RX:/ {arx=$3} /^rx-usecs:/ {ru=$2} END {printf "%s|%s", arx, ru}')
        printf '%s|%s\n' "${iface}" "${co}" >> "${prep}/coalesce_before.tsv"
        uh=$(ethtool -n "${iface}" rx-flow-hash udp4 2>/dev/null | awk '/IP SA/{f=f"s"} /IP DA/{f=f"d"} /TCP\/UDP src port/{f=f"f"} /TCP\/UDP dst port/{f=f"n"} END{print (f==""?"sd":f)}')
        printf '%s|%s\n' "${iface}" "${uh}" >> "${prep}/udp4_hash_before.tsv"
        nt=$(ethtool -k "${iface}" 2>/dev/null | awk '/^ntuple-filters:/ {print $2}')
        printf '%s|%s\n' "${iface}" "${nt:-off}" >> "${prep}/ntuple_before.tsv"
        ip -j -4 addr show dev "${iface}" > "${prep}/ip4_before_${iface}.json" 2>&1 || true
        zone=$(firewall-cmd --get-zone-of-interface="${iface}" 2>/dev/null || echo none)
        printf '%s|%s\n' "${iface}" "${zone:-none}" >> "${prep}/firewall_zone_before.tsv"
        for irq_file in /sys/class/net/${iface}/device/msi_irqs/*; do
            [ -e "${irq_file}" ] || continue
            irq=${irq_file##*/}
            printf '%s|%s|%s|%s\n' "${iface}" "${irq}" "$(cat "/proc/irq/${irq}/smp_affinity_list")" "${PORT_IRQ_CPUS[$iface]}" >> "${prep}/irq_before.tsv"
        done
    done
    ${SSH} bash -s -- "${REMOTE_RUN_DIR}" "${NIC_PERF_CONFIG}" <<'REMOTE'
set -e
run_dir="$1"; profile="$2"; . "$profile"; prep="$run_dir/00_PREP"
mkdir -p "$prep"
printf 'iface|mtu\n' > "$prep/mtu_before.tsv"
printf 'iface|irq|original|applied\n' > "$prep/irq_before.tsv"
printf 'iface|rx|tx\n' > "$prep/ring_before.tsv"
printf 'iface|zone\n' > "$prep/firewall_zone_before.tsv"
printf 'iface|adaptive_rx|rx_usecs\n' > "$prep/coalesce_before.tsv"
printf 'iface|udp4_hash\n' > "$prep/udp4_hash_before.tsv"
printf 'iface|ntuple\n' > "$prep/ntuple_before.tsv"
systemctl is-active irqbalance > "$prep/irqbalance_before.txt" 2>&1 || true
sysctl -n net.ipv4.ip_no_pmtu_disc > "$prep/ip_no_pmtu_disc_before.txt" 2>&1 || true
printf 'key|value\n' > "$prep/sysctl_before.tsv"
for key in net.core.rmem_max net.core.wmem_max net.core.rmem_default net.core.wmem_default net.ipv4.tcp_rmem net.ipv4.tcp_wmem net.core.netdev_max_backlog net.core.somaxconn net.ipv4.udp_rmem_min net.ipv4.udp_wmem_min net.ipv4.ip_no_pmtu_disc net.ipv4.ipfrag_high_thresh net.ipv4.ipfrag_low_thresh net.ipv4.ipfrag_max_dist net.ipv4.ipfrag_time net.core.netdev_budget net.core.netdev_budget_usecs; do
  printf '%s|%s\n' "$key" "$(sysctl -n "$key")" >> "$prep/sysctl_before.tsv"
done
for p in $REMOTE_PORT_LIST; do
  iface=${p%%:*}
  ring=$(ethtool -g "$iface" 2>/dev/null | awk '/Current hardware settings:/ {current=1; next} current && $1=="RX:" {rx=$2} current && $1=="TX:" {tx=$2} END {if (rx!="" && tx!="") printf "%s|%s",rx,tx}')
  [ -n "$ring" ] || exit 45
  printf '%s|%s\n' "$iface" "$ring" >> "$prep/ring_before.tsv"
  printf '%s|%s\n' "$iface" "$(cat "/sys/class/net/$iface/mtu")" >> "$prep/mtu_before.tsv"
  co=$(ethtool -c "$iface" 2>/dev/null | awk '/Adaptive RX:/ {arx=$3} /^rx-usecs:/ {ru=$2} END {printf "%s|%s", arx, ru}')
  printf '%s|%s\n' "$iface" "$co" >> "$prep/coalesce_before.tsv"
  uh=$(ethtool -n "$iface" rx-flow-hash udp4 2>/dev/null | awk '/IP SA/{f=f"s"} /IP DA/{f=f"d"} /TCP\/UDP src port/{f=f"f"} /TCP\/UDP dst port/{f=f"n"} END{print (f==""?"sd":f)}')
  printf '%s|%s\n' "$iface" "$uh" >> "$prep/udp4_hash_before.tsv"
  nt=$(ethtool -k "$iface" 2>/dev/null | awk '/^ntuple-filters:/ {print $2}')
  printf '%s|%s\n' "$iface" "${nt:-off}" >> "$prep/ntuple_before.tsv"
  ip -j -4 addr show dev "$iface" > "$prep/ip4_before_${iface}.json" 2>&1 || true
  zone=$(firewall-cmd --get-zone-of-interface="$iface" 2>/dev/null || echo none)
  printf '%s|%s\n' "$iface" "${zone:-none}" >> "$prep/firewall_zone_before.tsv"
  for irq_file in /sys/class/net/$iface/device/msi_irqs/*; do
    [ -e "$irq_file" ] || continue
    irq=${irq_file##*/}; cpus=${PEER_PORT_IRQ_CPUS[$iface]}
    printf '%s|%s|%s|%s\n' "$iface" "$irq" "$(cat "/proc/irq/$irq/smp_affinity_list")" "$cpus" >> "$prep/irq_before.tsv"
  done
done
REMOTE
}

restore_coalesce_local_and_peer() {
    if [ -f "${LOG_DIR}/00_PREP/coalesce_before.tsv" ]; then
        while IFS='|' read -r iface arx ru; do
            [ "${iface}" = iface ] && continue
            ethtool -C "${iface}" adaptive-rx "${arx}" rx-usecs "${ru}" 2>/dev/null || true
        done < "${LOG_DIR}/00_PREP/coalesce_before.tsv"
    fi
    ${SSH} bash -s -- "${REMOTE_RUN_DIR}" <<'REMOTE'
prep="$1/00_PREP"
if [ -f "$prep/coalesce_before.tsv" ]; then
  while IFS='|' read -r iface arx ru; do
    [ "$iface" = iface ] && continue
    ethtool -C "$iface" adaptive-rx "$arx" rx-usecs "$ru" 2>/dev/null || true
  done < "$prep/coalesce_before.tsv"
fi
REMOTE
}

apply_txgbe_stream_tuning() {
    local p iface
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        [ "${STEER_RX_FLOWS:-0}" = 1 ] && ethtool -K "${iface}" ntuple on 2>/dev/null || true
        [ -n "${TXGBE_UDP4_HASH:-}" ] && ethtool -N "${iface}" rx-flow-hash udp4 "${TXGBE_UDP4_HASH}" 2>/dev/null || true
        [ -n "${TXGBE_RX_USECS:-}" ] && ethtool -C "${iface}" adaptive-rx off rx-usecs "${TXGBE_RX_USECS}" 2>/dev/null || true
    done
    ${SSH} bash -s -- "${NIC_PERF_CONFIG}" <<'REMOTE'
. "$1"
for p in $REMOTE_PORT_LIST; do
  iface=${p%%:*}
  [ "${STEER_RX_FLOWS:-0}" = 1 ] && ethtool -K "$iface" ntuple on 2>/dev/null || true
  [ -n "${TXGBE_UDP4_HASH:-}" ] && ethtool -N "$iface" rx-flow-hash udp4 "$TXGBE_UDP4_HASH" 2>/dev/null || true
  [ -n "${TXGBE_RX_USECS:-}" ] && ethtool -C "$iface" adaptive-rx off rx-usecs "$TXGBE_RX_USECS" 2>/dev/null || true
done
REMOTE
}

restore_system() {
    RESTORE_ARMED=0
    set +u
    log "=== 恢复本次测试配置 ==="
    cleanup_stream_workers "${LOG_DIR}"
    manage_cx6_namespaces restore
    manage_cx6_steering restore
    restore_cx6_neighbours
    remove_test_notrack "${LOG_DIR}"
    { declare -f cleanup_stream_workers remove_test_notrack; echo 'cleanup_stream_workers "$1"'; echo 'remove_test_notrack "$1"'; } | ${SSH} bash -s -- "${REMOTE_RUN_DIR}"
    [ -n "${SAR_PID:-}" ] && stop_sar
    local p iface subnet pid port current
    if [ -f "${SERVER_PIDS_FILE:-}" ]; then
        while IFS='|' read -r pid port iface; do
            [ -n "${pid:-}" ] || continue
            if [ -r "/proc/${pid}/cmdline" ] && tr '\0' ' ' < "/proc/${pid}/cmdline" | grep -q "netserver.*-p ${port}"; then kill "${pid}" 2>/dev/null || true; fi
        done < "${SERVER_PIDS_FILE}"
    fi
    while IFS="|" read -r iface addr; do [ "$iface" = iface ] && continue; ip addr del "$addr" dev "$iface" 2>/dev/null || true; done < "${LOG_DIR}/00_PREP/addresses_added.tsv"
    while IFS='|' read -r iface rx tx; do [ "${iface}" = iface ] && continue; ethtool -G "${iface}" rx "${rx}" tx "${tx}" 2>/dev/null || true; done < "${LOG_DIR}/00_PREP/ring_before.tsv"
    restore_coalesce_local_and_peer
    while IFS='|' read -r iface uh; do [ "${iface}" = iface ] && continue; ethtool -N "${iface}" rx-flow-hash udp4 "${uh}" 2>/dev/null || true; done < "${LOG_DIR}/00_PREP/udp4_hash_before.tsv"
    while IFS='|' read -r iface nt; do [ "${iface}" = iface ] && continue; ethtool -K "${iface}" ntuple "${nt}" 2>/dev/null || true; done < "${LOG_DIR}/00_PREP/ntuple_before.tsv"
    while IFS='|' read -r iface mtu; do [ "${iface}" = iface ] && continue; ip link set dev "${iface}" mtu "${mtu}" 2>/dev/null || true; done < "${LOG_DIR}/00_PREP/mtu_before.tsv"
    while IFS='|' read -r iface irq original applied; do
        [ "${iface}" = iface ] && continue
        printf '%s\n' "${original}" > "/proc/irq/${irq}/smp_affinity_list" 2>/dev/null || true
    done < "${LOG_DIR}/00_PREP/irq_before.tsv"
    while IFS='|' read -r key value; do [ "${key}" = key ] && continue; sysctl -w "${key}=${value}" >/dev/null 2>&1 || true; done < <(tac "${LOG_DIR}/00_PREP/sysctl_before.tsv")
    while IFS='|' read -r key value; do [ "${key}" = key ] && continue; current=$(sysctl -n "${key}" 2>/dev/null || echo UNKNOWN); printf '%s|%s|%s|%s\n' "${key}" "${value}" "${current}" "$([ "${value}" = "${current}" ] && echo RESTORED || echo MISMATCH)"; done < "${LOG_DIR}/00_PREP/sysctl_before.tsv" > "${LOG_DIR}/00_PREP/sysctl_restore_readback_local.tsv"
    if systemctl is-active --quiet firewalld; then
        while IFS='|' read -r iface zone; do [ "${iface}" = iface ] && continue; [ "${zone}" = trusted ] && continue; firewall-cmd --zone=trusted --remove-interface="${iface}" >/dev/null 2>&1 || true; [ "${zone}" = none ] || firewall-cmd --zone="${zone}" --add-interface="${iface}" >/dev/null 2>&1 || true; done < "${LOG_DIR}/00_PREP/firewall_zone_before.tsv"
    fi
    while IFS='|' read -r iface irq original applied; do
        [ "${iface}" = iface ] && continue
        current=$(cat "/proc/irq/${irq}/smp_affinity_list" 2>/dev/null || true)
        printf '%s|%s|%s|%s|%s\n' "${iface}" "${irq}" "${original}" "${current}" "$([ "${current}" = "${original}" ] && echo RESTORED || echo MISMATCH)" >> "${LOG_DIR}/00_PREP/irq_restore_prebalance.tsv"
    done < "${LOG_DIR}/00_PREP/irq_before.tsv"
    printf 'iface|old_rx|now_rx|old_tx|now_tx|status\n' > "${LOG_DIR}/00_PREP/ring_restore_readback.tsv"
    while IFS='|' read -r iface old_rx old_tx; do [ "${iface}" = iface ] && continue; now=$(ethtool -g "${iface}" | awk '/Current hardware settings:/ {current=1; next} current && $1=="RX:" {r=$2} current && $1=="TX:" {t=$2} END {printf "%s|%s",r,t}'); IFS='|' read -r now_rx now_tx <<< "${now}"; status=RESTORED; [ "${old_rx}" = "${now_rx}" ] && [ "${old_tx}" = "${now_tx}" ] || status=MISMATCH; printf '%s|%s|%s|%s|%s|%s\n' "${iface}" "${old_rx}" "${now_rx}" "${old_tx}" "${now_tx}" "${status}" >> "${LOG_DIR}/00_PREP/ring_restore_readback.tsv"; done < "${LOG_DIR}/00_PREP/ring_before.tsv"
    if [ "$(cat "${LOG_DIR}/00_PREP/irqbalance_before.txt" 2>/dev/null)" = active ]; then systemctl start irqbalance 2>/dev/null || true; fi
    ${SSH} bash -s -- "${REMOTE_RUN_DIR}" "${NIC_PERF_CONFIG}" <<'REMOTE'
set +e
run_dir="$1"; profile="$2"; . "$profile"; prep="$run_dir/00_PREP"
while IFS='|' read -r pid port iface; do [ -n "$pid" ] || continue; if [ -r /proc/$pid/cmdline ] && tr '\0' ' ' < /proc/$pid/cmdline | grep -q "netserver.*-p $port"; then kill "$pid" 2>/dev/null; fi; done < "$prep/netserver.pids"
while IFS="|" read -r iface addr; do [ "$iface" = iface ] && continue; ip addr del "$addr" dev "$iface" 2>/dev/null; done < "$prep/addresses_added.tsv"
while IFS='|' read -r iface rx tx; do [ "$iface" = iface ] && continue; ethtool -G "$iface" rx "$rx" tx "$tx" 2>/dev/null; done < "$prep/ring_before.tsv"
while IFS='|' read -r iface uh; do [ "$iface" = iface ] && continue; ethtool -N "$iface" rx-flow-hash udp4 "$uh" 2>/dev/null; done < "$prep/udp4_hash_before.tsv"
while IFS='|' read -r iface nt; do [ "$iface" = iface ] && continue; ethtool -K "$iface" ntuple "$nt" 2>/dev/null; done < "$prep/ntuple_before.tsv"
while IFS='|' read -r iface mtu; do [ "$iface" = iface ] && continue; ip link set dev "$iface" mtu "$mtu" 2>/dev/null; done < "$prep/mtu_before.tsv"
while IFS='|' read -r iface irq original applied; do [ "$iface" = iface ] && continue; printf '%s\n' "$original" > "/proc/irq/$irq/smp_affinity_list" 2>/dev/null; done < "$prep/irq_before.tsv"
while IFS='|' read -r key value; do [ "$key" = key ] && continue; sysctl -w "$key=$value" >/dev/null 2>&1; done < <(tac "$prep/sysctl_before.tsv")
while IFS='|' read -r key value; do [ "$key" = key ] && continue; current=$(sysctl -n "$key" 2>/dev/null || echo UNKNOWN); verdict=RESTORED; [ "$current" = "$value" ] || verdict=MISMATCH; printf '%s|%s|%s|%s\n' "$key" "$value" "$current" "$verdict"; done < "$prep/sysctl_before.tsv" > "$prep/sysctl_restore_readback.tsv"
if systemctl is-active --quiet firewalld; then while IFS='|' read -r iface zone; do [ "$iface" = iface ] && continue; [ "$zone" = trusted ] && continue; firewall-cmd --zone=trusted --remove-interface="$iface" >/dev/null 2>&1; [ "$zone" = none ] || firewall-cmd --zone="$zone" --add-interface="$iface" >/dev/null 2>&1; done < "$prep/firewall_zone_before.tsv"; fi
while IFS='|' read -r iface irq original applied; do
  [ "$iface" = iface ] && continue
  current=$(cat "/proc/irq/$irq/smp_affinity_list" 2>/dev/null)
  verdict=RESTORED; [ "$current" = "$original" ] || verdict=MISMATCH
  printf '%s|%s|%s|%s|%s\n' "$iface" "$irq" "$original" "$current" "$verdict" >> "$prep/irq_restore_prebalance.tsv"
done < "$prep/irq_before.tsv"
printf 'iface|old_rx|now_rx|old_tx|now_tx|status\n' > "$prep/ring_restore_readback.tsv"
while IFS='|' read -r iface old_rx old_tx; do [ "$iface" = iface ] && continue; now=$(ethtool -g "$iface" | awk '/Current hardware settings:/ {current=1; next} current && $1=="RX:" {r=$2} current && $1=="TX:" {t=$2} END {printf "%s|%s",r,t}'); IFS='|' read -r now_rx now_tx <<< "$now"; status=RESTORED; [ "$old_rx" = "$now_rx" ] && [ "$old_tx" = "$now_tx" ] || status=MISMATCH; printf '%s|%s|%s|%s|%s|%s\n' "$iface" "$old_rx" "$now_rx" "$old_tx" "$now_tx" "$status" >> "$prep/ring_restore_readback.tsv"; done < "$prep/ring_before.tsv"
if [ "$(cat "$prep/irqbalance_before.txt" 2>/dev/null)" = active ]; then systemctl start irqbalance 2>/dev/null; fi
REMOTE
    ip -br addr > "${LOG_DIR}/00_PREP/ip_after_restore_local.txt" 2>&1 || true
    manage_cx6_qdisc restore
    restore_test_rps "${LOG_DIR}"
    { declare -f restore_test_rps; echo 'restore_test_rps "$1"'; } | ${SSH} bash -s -- "${REMOTE_RUN_DIR}"
    restore_test_xps "${LOG_DIR}"
    { declare -f restore_test_xps; echo 'restore_test_xps "$1"'; } | ${SSH} bash -s -- "${REMOTE_RUN_DIR}"
    for p in ${PORT_LIST}; do iface=${p%%:*}; printf '%s|%s|%s\n' "${iface}" "$(cat "/sys/class/net/${iface}/mtu" 2>/dev/null)" "$(systemctl is-active irqbalance 2>/dev/null)"; done > "${LOG_DIR}/00_PREP/restore_readback_local.tsv"
    log "地址、MTU、IRQ、Coalesce、Hash 与防火墙区域已恢复"
}

set_mtu_all() {
    local mtu=$1 p iface peer_pid rc=0
    CURRENT_MTU=$mtu
    log "=== 设置所有测试网口 MTU=${mtu} (双端并行) ==="
    ${SSH} "for p in ${REMOTE_PORT_LIST}; do iface=\${p%%:*}; [ \$(cat /sys/class/net/\$iface/mtu) = '$mtu' ] || ip link set dev \$iface mtu '$mtu' || exit; done" < /dev/null & peer_pid=$!
    for p in $PORT_LIST; do
        iface=${p%%:*}
        [ "$(cat /sys/class/net/$iface/mtu)" = "$mtu" ] || ip link set dev "$iface" mtu "$mtu" || rc=1
    done
    wait "$peer_pid" || rc=1
    [ "$rc" = 0 ] || return 1
    manage_cx6_namespaces mtu "$mtu" || return 1
    setup_cx6_rps || return 1
    setup_cx6_xps || return 1
    manage_cx6_steering apply || return 1
    manage_cx6_qdisc apply || return 1
    setup_cx6_neighbours
}

SAR_PID=""
MPSTAT_PID=""
start_sar() {
    SAR_LOCAL_LOG="$1"
    LC_ALL=C mpstat -P ALL "${SAR_INTERVAL:-2}" > "$1.cpu.log" 2>&1 & MPSTAT_PID=$!
    SAR_REMOTE_LOG="${REMOTE_RUN_DIR}/$(basename "$1").log"
    SAR_REMOTE_PID_FILE="${SAR_REMOTE_LOG}.pid"
    LC_ALL=C S_TIME_FORMAT=ISO sar -n DEV "${SAR_INTERVAL:-2}" >> "$1" & SAR_PID=$!
    ${SSH} "mkdir -p '${REMOTE_RUN_DIR}'; LC_ALL=C nohup mpstat -P ALL '${SAR_INTERVAL:-2}' > '${SAR_REMOTE_LOG}.cpu.log' 2>&1 < /dev/null & echo \$! > '${SAR_REMOTE_LOG}.cpu.pid'; LC_ALL=C S_TIME_FORMAT=ISO nohup sar -n DEV '${SAR_INTERVAL:-2}' > '${SAR_REMOTE_LOG}' 2>&1 < /dev/null & echo \$! > '${SAR_REMOTE_PID_FILE}'"
}
stop_sar() {
    [ -n "${SAR_PID:-}" ] && kill "${SAR_PID}" 2>/dev/null || true
    wait "${SAR_PID:-}" 2>/dev/null || true
    SAR_PID=""
    if [ -n "${MPSTAT_PID:-}" ]; then kill "$MPSTAT_PID" 2>/dev/null || true; wait "$MPSTAT_PID" 2>/dev/null || true; MPSTAT_PID=""; fi
    ${SSH} "if [ -s '${SAR_REMOTE_PID_FILE:-/nonexistent}' ]; then pid=\$(cat '${SAR_REMOTE_PID_FILE}'); if [ -r /proc/\$pid/cmdline ] && tr '\0' ' ' < /proc/\$pid/cmdline | grep -q 'sar -n DEV'; then kill \$pid 2>/dev/null || true; fi; fi; sleep 1; cat '${SAR_REMOTE_LOG:-/nonexistent}' 2>/dev/null" > "${SAR_LOCAL_LOG:-/dev/null}.peer" 2>/dev/null || true
    ${SSH} "if [ -f '${SAR_REMOTE_LOG}.cpu.pid' ]; then pid=\$(cat '${SAR_REMOTE_LOG}.cpu.pid'); if [ -r /proc/\$pid/cmdline ] && tr '\0' ' ' < /proc/\$pid/cmdline | grep -q mpstat; then kill \$pid 2>/dev/null || true; fi; cat '${SAR_REMOTE_LOG}.cpu.log'; fi" > "${SAR_LOCAL_LOG}.cpu.log.peer" 2>/dev/null || true
    sleep 1
}

check_sar_bw() {
    python3 "${SCRIPT_DIR}/cx6_stream_worker.py" sar --log "$1" --iface "$2" --direction "$3" \
        --start "${CURRENT_WINDOW_START}" --end "${CURRENT_WINDOW_END}" --interval "${SAR_INTERVAL:-2}" \
        --threshold "${PASS_MBPS}" --json-output "$1.$2.$3.window.json"
}

np_port() {
    local port="${PORT_NETSERVER_PORT[$1]:-}"
    [ -n "${port}" ] || { echo "NO_PORT_FOR_$1" >&2; return 2; }
    echo "${port}"
}

peer_np_port() {
    local pif
    pif=$(peer_iface "$1") || return 2
    local port="${PEER_PORT_NETSERVER_PORT[$pif]:-}"
    [ -n "${port}" ] || { echo "NO_PEER_PORT_FOR_${pif}" >&2; return 2; }
    echo "${port}"
}

bind_cmd() {
    local iface="$1" cpus="${PORT_APP_CPUS[$1]:-}" node="${PORT_NETPERF_NODE[$1]:-}"
    [ -n "${cpus}" ] && [ -n "${node}" ] || { echo "NO_BINDING_FOR_${iface}" >&2; return 2; }
    printf 'numactl --physcpubind=%s --membind=%s' "${cpus}" "${node}"
}

worker_port_metrics() {
    python3 - "$1" "$2" <<'PY'
import json, sys
try:
    p=json.load(open(sys.argv[1]))['ports'][sys.argv[2]]
    print('|'.join(str(p[k]) for k in ('mbps','lost','errors','failed_flows','sent','received','extra')))
except (OSError,ValueError,KeyError):
    print('0|0|1|1|0|0|0')
PY
}

cleanup_stream_workers() {
    local run_dir=$1 file pid command
    while IFS= read -r file; do
        pid=$(cat "$file" 2>/dev/null) || continue
        [[ "$pid" =~ ^[0-9]+$ ]] || continue
        [ -r "/proc/$pid/cmdline" ] || continue
        command=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null) || continue
        if [[ "$command" == *cx6_stream_worker.py* && "$command" == *"$run_dir"* ]]; then
            kill -TERM "$pid" 2>/dev/null || true
        fi
    done < <(find "$run_dir" -type f -name worker.pid 2>/dev/null)
}

run_stream_batch() {
    local type=$1 mtu=$2 dirname=$3 gi=$4 group=$5 size=$6 bi=$7
    local proto=${type%_STREAM} group_dir="${LOG_DIR}/${dirname}/group${gi}"
    local phase_name="${proto}_UNI" streams=${TCP_STREAMS} reverse_streams=${TCP_REVERSE_STREAMS} netperf_dir="$NETPERF_BIN_DIR" send_buffer=16M
    [ "$bi" = 1 ] && phase_name="${proto}_BI"
    local sample_key="${phase_name}:${mtu}:${size}"
    if [[ " ${NIC_PERF_SKIP_SAMPLES:-} " == *" ${sample_key} "* ]]; then
        log "[REUSE] ${sample_key}: retained completed sample evidence"
        return 0
    fi
    local target_mbps="${UDP_TARGET_MBPS:-9750}" burst_bytes="${UDP_BURST_BYTES:-32768}" strict_udp="${QDISC_STRICT_UDP:-0}"
    if [ "$type" = UDP_STREAM ]; then
        netperf_dir=${UDP_NETPERF_BIN_DIR:-$NETPERF_BIN_DIR}
        send_buffer=${UDP_SEND_BUFFER:-16M}
        streams=${UDP_STREAMS_UNI}; [ "$bi" = 1 ] && streams=${UDP_STREAMS_BI}
        streams=${UDP_STREAMS_BY_SIZE[${mtu}:${size}]:-${UDP_STREAMS_BY_SIZE[$size]:-$streams}}
        target_mbps=${UDP_TARGET_MBPS_BY_SIZE[${mtu}:${size}]:-${UDP_TARGET_MBPS_BY_SIZE[$size]:-$target_mbps}}
        burst_bytes=${UDP_BURST_BYTES_BY_SIZE[${mtu}:${size}]:-${UDP_BURST_BYTES_BY_SIZE[$size]:-$burst_bytes}}
        strict_udp=${QDISC_STRICT_UDP_BY_SIZE[${mtu}:${size}]:-${QDISC_STRICT_UDP_BY_SIZE[$size]:-$strict_udp}}
        reverse_streams=$streams
    fi
    if [ "$type" = TCP_STREAM ] && [ "$bi" = 1 ]; then
        streams=${TCP_BI_STREAMS_BY_MTU[$mtu]:-$streams}
        reverse_streams=${TCP_BI_STREAMS_BY_MTU[$mtu]:-$reverse_streams}
    fi
    mkdir -p "$group_dir"
    local sar_log="$group_dir/sar_${size}.log" p iface pif subnet local_pid peer_pid local_rc=0 peer_rc=0
    local port_args=() peer_port_args=() local_command=() remote_command=() quoted remote_out
    for p in $group; do
        iface=${p%%:*}; subnet=${p##*:}
        pif=$(peer_iface "$iface") || return 2
        port_args+=(--port "${iface}|${subnet}|${PORT_APP_CPUS[$iface]}|${PORT_NETPERF_NODE[$iface]}|${PEER_PORT_SERVER_CPUS[$pif]}|${PEER_PORT_NETSERVER_PORT[$pif]}")
        peer_port_args+=(--port "${pif}|${subnet}|${PEER_PORT_APP_CPUS[$pif]}|${PEER_PORT_NETPERF_NODE[$pif]}|${PORT_SERVER_CPUS[$iface]}|${PORT_NETSERVER_PORT[$iface]}")
    done
    log "--- ${phase_name} MTU=${mtu} group${gi} size=${size}B streams=${streams} target=${target_mbps}Mbps strict=${strict_udp} duration=${TEST_DURATION}s ---"
    manage_cx6_qdisc apply "$type" "$size" "$mtu" "$streams" "$target_mbps" "$strict_udp" || { TEST_RESULTS[QDISC_SETUP]=FAIL; return 1; }
    start_sar "$sar_log"
    local launch=$(( $(date +%s) + 3 ))
    CURRENT_WINDOW_START=$(( launch + ${MEASURE_WARMUP:-2} ))
    CURRENT_WINDOW_END=$(( launch + TEST_DURATION - ${MEASURE_TAIL:-1} ))
    printf 'launch=%s\nstart=%s\nend=%s\n' "$launch" "$CURRENT_WINDOW_START" "$CURRENT_WINDOW_END" > "$group_dir/window_${size}.txt"
    local_command=(python3 "${SCRIPT_DIR}/cx6_stream_worker.py" run --output "$group_dir/local_${size}" \
        --binary "$netperf_dir" --send-buffer "$send_buffer" --data-port-base "${UDP_DATA_PORT_BASE:-0}" --tcp-fanout "${TCP_FANOUT:-0}" --timer-min-us "${UDP_TIMER_MIN_INTERVAL_US:-0}" --protocol "$type" --size "$size" --streams "$streams" --duration "$TEST_DURATION" \
        --netns-prefix "${ACTIVE_NETNS_PREFIX:-}" --start-epoch "$launch" --fanout "${UDP_FANOUT:-8}" --source-first "${UDP_LOCAL_FIRST:-1}" --target-first "${UDP_PEER_FIRST:-101}" \
        --source-suffix "$LOCAL_IP_SUFFIX" --target-suffix "$PEER_IP_SUFFIX" --target-mbps "$target_mbps" \
        --pacing "${UDP_PACING_METHOD:-kernel}" --pacing-floor "${UDP_PACING_FLOOR_MBPS:-9300}" --alias-stride "${UDP_ALIAS_STRIDE:-1}" --target-fanout "${UDP_TARGET_FANOUT:-0}" --burst-bytes "$burst_bytes" --connected "${UDP_CONNECTED:-1}" --remote-connected "${UDP_REMOTE_CONNECTED:-0}" "${port_args[@]}")
    "${local_command[@]}" > "$group_dir/local_${size}.worker.log" 2>&1 & local_pid=$!
    if [ "$bi" = 1 ]; then
        remote_out="${REMOTE_RUN_DIR}/${dirname}/group${gi}/peer_${size}"
        remote_command=(python3 "${SCRIPT_DIR}/cx6_stream_worker.py" run --output "$remote_out" \
            --binary "$netperf_dir" --send-buffer "$send_buffer" --data-port-base "${UDP_DATA_PORT_BASE:-0}" --tcp-fanout "${TCP_FANOUT:-0}" --timer-min-us "${UDP_TIMER_MIN_INTERVAL_US:-0}" --protocol "$type" --size "$size" --streams "$reverse_streams" --duration "$TEST_DURATION" \
            --netns-prefix "${ACTIVE_NETNS_PREFIX:-}" --start-epoch "$launch" --fanout "${UDP_FANOUT:-8}" --source-first "${UDP_PEER_FIRST:-101}" --target-first "${UDP_LOCAL_FIRST:-1}" \
            --source-suffix "$PEER_IP_SUFFIX" --target-suffix "$LOCAL_IP_SUFFIX" --target-mbps "$target_mbps" \
            --pacing "${UDP_PACING_METHOD:-kernel}" --pacing-floor "${UDP_PACING_FLOOR_MBPS:-9300}" --alias-stride "${UDP_ALIAS_STRIDE:-1}" --target-fanout "${UDP_TARGET_FANOUT:-0}" --burst-bytes "$burst_bytes" --connected "${UDP_CONNECTED:-1}" --remote-connected "${UDP_REMOTE_CONNECTED:-0}" "${peer_port_args[@]}")
        printf -v quoted '%q ' "${remote_command[@]}"
        ${SSH} "$quoted" > "$group_dir/peer_${size}.worker.log" 2>&1 < /dev/null & peer_pid=$!
    fi
    wait "$local_pid" || local_rc=$?
    if [ "$bi" = 1 ]; then wait "$peer_pid" || peer_rc=$?; fi
    stop_sar
    if [ "$bi" = 1 ]; then
        mkdir -p "$group_dir/peer_${size}"
        ${SSH} "tar -C '$remote_out' -cf - ." < /dev/null | tar -C "$group_dir/peer_${size}" -xf - || peer_rc=1
    fi
    local bw lost errors failed sent received extra sl sp sl_bw sp_bw verdict direction result_file smode pmode worker_rc metric_iface
    for p in $group; do
        iface=${p%%:*}
        pif=$(peer_iface "$iface")
        for direction in TX RX; do
            [ "$direction" = RX ] && [ "$bi" != 1 ] && continue
            result_file="$group_dir/local_${size}/result.json"; smode=tx; pmode=rx; worker_rc=$local_rc; metric_iface=$iface
            if [ "$direction" = RX ]; then result_file="$group_dir/peer_${size}/result.json"; smode=rx; pmode=tx; worker_rc=$peer_rc; metric_iface=$pif; fi
            IFS='|' read -r bw lost errors failed sent received extra < <(worker_port_metrics "$result_file" "$metric_iface")
            verdict=$(bw_verdict "$bw")
            sl=$(check_sar_bw "$sar_log" "$iface" "$smode")
            sp=$(check_sar_bw "$sar_log.peer" "$pif" "$pmode")
            sl_bw=${sl%% *}; sp_bw=${sp%% *}
            [ "${sl#* }" = PASS ] && [ "${sp#* }" = PASS ] || verdict='FAIL(sar)'
            if [ "$type" = UDP_STREAM ]; then
                [ -f "$LOG_DIR/udp_delivery.csv" ] || echo 'phase,mtu,direction,iface,peer_iface,size,sent,received,lost,extra,send_errors,failed_flows' > "$LOG_DIR/udp_delivery.csv"
                echo "$phase_name,$mtu,$direction,$iface,$pif,$size,$sent,$received,$lost,$extra,$errors,$failed" >> "$LOG_DIR/udp_delivery.csv"
                [ "$lost" = 0 ] && [ "$extra" = 0 ] && [ "$errors" = 0 ] || verdict='FAIL(loss)'
            fi
            [ "$worker_rc" = 0 ] && [ "$failed" = 0 ] || verdict='FAIL(worker)'
            log "[RESULT] $phase_name mtu$mtu $direction ${iface}<->${pif} size=${size}B receiver=${bw}Mbps sar_local=${sl_bw}Mbps sar_peer=${sp_bw}Mbps lost=${lost} errors=${errors} -> $verdict"
            record_result "$phase_name" "$mtu" "$direction" "$iface" "$size" "$bw" "$verdict"
            update_report_bw "$([ "$bi" = 1 ] && echo BI || echo UNI)" "$proto" "$mtu" "$iface" "$bw" "$size"
        done
    done
}

bw_verdict() { awk -v b="$1" -v th="${PASS_MBPS}" 'BEGIN {print (b+0 >= th) ? "PASS" : "FAIL"}'; }

update_report_bw() {
    local key="$1|$2|$3|$4" cur
    cur="${REPORT_BW[$key]:-}"
    if [ -z "${cur}" ] || awk -v a="$5" -v b="${cur%% *}" 'BEGIN{exit !(a<b)}'; then
        REPORT_BW[$key]="$5 $6"
    fi
}

phase_stream_uni() {
    local type=$1 mtu=$2 dirname=$3 sizes group size gi=0
    [ "$type" = TCP_STREAM ] && sizes="$TCP_SIZES" || sizes="$UDP_SIZES"
    local skip_key="${type%_STREAM}_UNI:${mtu}"
    if [[ " ${NIC_PERF_SKIP_CASES:-} " == *" ${skip_key} "* ]]; then log "[REUSE] ${skip_key}: retained completed evidence"; return 0; fi
    set_mtu_all "$mtu" || { TEST_RESULTS[SETUP]=FAIL; return 1; }
    for group in "${TEST_GROUPS[@]}"; do
        gi=$((gi+1))
        for size in $sizes; do run_stream_batch "$type" "$mtu" "$dirname" "$gi" "$group" "$size" 0; done
    done
}

phase_stream_bi() {
    local type=$1 mtu=$2 dirname=$3 sizes group size gi=0
    [ "$type" = TCP_STREAM ] && sizes="$TCP_SIZES" || sizes="$UDP_SIZES"
    local skip_key="${type%_STREAM}_BI:${mtu}"
    if [[ " ${NIC_PERF_SKIP_CASES:-} " == *" ${skip_key} "* ]]; then log "[REUSE] ${skip_key}: retained completed evidence"; return 0; fi
    set_mtu_all "$mtu" || { TEST_RESULTS[SETUP]=FAIL; return 1; }
    for group in "${TEST_GROUPS[@]}"; do
        gi=$((gi+1))
        for size in $sizes; do run_stream_batch "$type" "$mtu" "$dirname" "$gi" "$group" "$size" 1; done
    done
}

phase_latency() {
    local mtu=$1 dirname=$2
    restore_coalesce_local_and_peer
    set_mtu_all "${mtu}"
    local phase_dir="${LOG_DIR}/${dirname}"
    mkdir -p "${phase_dir}"
    local p iface subnet timeout_sec
    timeout_sec=$((RR_DURATION + 10))
    for p in ${PORT_LIST}; do
        iface=${p%%:*}; subnet=${p##*:}
        log "--- TCP_RR 延时 MTU=${mtu} ${iface} 1B ---"
        local ns_cmd=(); [ -z "${ACTIVE_NETNS_PREFIX:-}" ] || ns_cmd=(ip netns exec "${ACTIVE_NETNS_PREFIX}${iface}")
        timeout ${timeout_sec} "${ns_cmd[@]}" $(bind_cmd ${iface} 1) ${NETPERF_BIN_DIR}/netperf -t TCP_RR -H $(iface_ip ${subnet} 2) -B $(iface_ip ${subnet} 1) \
            -p $(peer_np_port ${iface}) -l ${RR_DURATION} -- -r 1B \
            -O "MIN_LATENCY, MAX_LATENCY, MEAN_LATENCY, P50_LATENCY, P90_LATENCY, P99_LATENCY, P999_LATENCY, P9999_LATENCY, STDDEV_LATENCY, THROUGHPUT, THROUGHPUT_UNITS" \
            2>&1 | tee "${phase_dir}/${iface}_rr.log"
        [ ${PIPESTATUS[0]} -eq 124 ] && warn "LATENCY ${iface} 超时 (${timeout_sec}s)"
        local mean_lat
        mean_lat=$(tail -1 "${phase_dir}/${iface}_rr.log" | awk -F '[ ,]+' '{print $3}')
        mean_lat=${mean_lat:-NA}
        log "[RESULT] LATENCY mtu${mtu} ${iface} mean=${mean_lat}us"
        record_result "LATENCY" "${mtu}" "RR" "${iface}" "1" "${mean_lat}" "INFO"
        REPORT_LAT["${iface}|${mtu}"]="${mean_lat}"
    done
}

collect_ethtool_stats() {
    local tag="$1" dir="$2" p iface pif remote_dir="${REMOTE_RUN_DIR}/ethtool_$1"
    mkdir -p "${dir}"
    for p in ${PORT_LIST}; do iface=${p%%:*}; ethtool -S "${iface}" > "${dir}/ethtool_${tag}_${iface}.log" 2>&1; done
    ${SSH} "mkdir -p '${remote_dir}'; for p in ${REMOTE_PORT_LIST}; do iface=\${p%%:*}; ethtool -S \$iface > '${remote_dir}/ethtool_'\$iface'.log' 2>&1; done"
    for p in ${REMOTE_PORT_LIST}; do pif=${p%%:*}; ${SSH} "cat '${remote_dir}/ethtool_'${pif}'.log'" > "${dir}/ethtool_${tag}_peer_${pif}.log" 2>&1 || true; done
}

phase_logcheck() {
    log "=== 测试时间窗日志/计数检查 ==="
    local dir="${LOG_DIR}/11_LOGCHECK" p iface pif before after delta bad_local="" bad_peer="" hits
    mkdir -p "${dir}"
    dmesg -T > "${dir}/dmesg_after_local.log" 2>&1 || dmesg > "${dir}/dmesg_after_local.log" 2>&1 || true
    cp /var/log/messages "${dir}/messages_after_local.log" 2>/dev/null || cp /var/log/syslog "${dir}/messages_after_local.log" 2>/dev/null || true
    printf 'SKIPPED_BY_USER_SCOPE: IPMI/BMC excluded\n' > "${dir}/sel_after_local.log"
    ${SSH} 'dmesg -T 2>/dev/null || dmesg' > "${dir}/dmesg_after_peer.log" 2>&1 || true
    ${SSH} 'cat /var/log/messages 2>/dev/null || cat /var/log/syslog 2>/dev/null' > "${dir}/messages_after_peer.log" 2>&1 || true
    printf 'SKIPPED_BY_USER_SCOPE: IPMI/BMC excluded\n' > "${dir}/sel_after_peer.log"
    collect_ethtool_stats after "${dir}"
    local critical='txgbe.*\b(fail|failed|failure|reset|hang|hung|timeout)\b|NETDEV.*WATCHDOG|Hardware Error|Kernel panic|Oops:|BUG:'
    for side in local peer; do
        diff -u "${LOG_DIR}/00_PREP/dmesg_before_${side}.log" "${dir}/dmesg_after_${side}.log" 2>/dev/null | grep '^+' | grep -v '^+++' | grep -v 'changing MTU' | grep -iE "${critical}" >> "${dir}/new_nic_errors.log" || true
        diff -u "${LOG_DIR}/00_PREP/messages_before_${side}.log" "${dir}/messages_after_${side}.log" 2>/dev/null | grep '^+' | grep -v '^+++' | grep -v 'changing MTU' | grep -iE "${critical}" >> "${dir}/new_nic_errors.log" || true
    done
    hits=$(cat "${dir}/new_nic_errors.log" 2>/dev/null || true)
    if [ -n "${hits}" ]; then TEST_RESULTS[LOGCHECK_DMESG]=FAIL; warn "新增 NIC/内核异常日志: ${hits}"; else TEST_RESULTS[LOGCHECK_DMESG]=PASS; log "双端 dmesg 时间窗内无 NIC/内核异常"; fi
    for p in ${PORT_LIST}; do
        iface=${p%%:*}
        pif=$(peer_iface "${iface}")
        for side in local peer; do
            if [ "${side}" = local ]; then
                before="${LOG_DIR}/00_PREP/ethtool_before_${iface}.log"; after="${dir}/ethtool_after_${iface}.log"
            else
                before="${LOG_DIR}/00_PREP/ethtool_before_peer_${pif}.log"; after="${dir}/ethtool_after_peer_${pif}.log"
            fi
            delta=$(awk 'NR==FNR {if ($2 ~ /^[0-9]+$/) b[$1]=$2; next} /rx_crc_errors|rx_missed_errors|tx_timeout_count|rx_fifo_errors|tx_fifo_errors|rx_length_errors|rx_over_errors|rx_discards_phy|rx_out_of_buffer/ {if ($2 !~ /^[0-9]+$/ || !($1 in b) || $2 < b[$1]) bad=1; else {n++; if (($2-b[$1])>0) s+=($2-b[$1])}} END {if (!n || bad) exit 2; print s+0}' "${before}" "${after}" 2>/dev/null) || delta=UNAVAILABLE
            if [ "$delta" = UNAVAILABLE ]; then
                if [ "$side" = local ]; then bad_local+=" ${iface}(COUNTERS_UNAVAILABLE)"; else bad_peer+=" ${pif}(COUNTERS_UNAVAILABLE)"; fi
            elif [ "$delta" -gt 0 ]; then
                if [ "$side" = local ]; then bad_local+=" ${iface}(+${delta})"; else bad_peer+=" ${pif}(+${delta})"; fi
            fi
        done
    done
    if [ -z "${bad_local}${bad_peer}" ]; then TEST_RESULTS[LOGCHECK_DROPS]=PASS; log "双端待测网口硬件错误计数无新增"; else TEST_RESULTS[LOGCHECK_DROPS]=FAIL; warn "计数器增量 local=${bad_local} peer=${bad_peer}"; fi
    TEST_RESULTS[LOGCHECK_BMC]="INFO"
    log "双端 dmesg/messages 与 ethtool 前后原始记录已保存 (BMC SEL 按用户约束跳过)"
}

gen_report_section() {
    local mode=$1 rf=$2
    {
        echo "服务器型号,${SERVER_MODEL}"
        echo "测试网卡型号,${NIC_MODEL}"
        echo "测试工具版本,${NETPERF_VER}"
        echo "编号,测试类型,测试命令,Throughput(10^6bits/sec),Latency（Microseconds）"
        local p iface cpn proto mtu key val bw size lat subnet
        for p in ${PORT_LIST}; do
            iface=${p%%:*}; subnet=${p##*:}
            cpn=$(card_port_name "${iface}")
            local first=1
            for proto in TCP UDP; do
                for mtu in 1500 9000; do
                    key="${mode}|${proto}|${mtu}|${iface}"
                    val="${REPORT_BW[$key]:-NA -}"
                    bw="${val%% *}"; size="${val##* }"
                    [ "${val}" = "NA -" ] && { bw="NA"; size="-"; }
                    local namecol=""
                    [ ${first} -eq 1 ] && { namecol="${cpn}（带宽）"; first=0; }
                    echo "${namecol},${proto}_STREAM MTU${mtu},\"${NETPERF_BIN_DIR}/netperf -t ${proto}_STREAM -H $(iface_ip ${subnet} 2) -l ${TEST_DURATION} -- -m ${size}\",${bw},"
                done
            done
        done
        for p in ${PORT_LIST}; do
            iface=${p%%:*}; subnet=${p##*:}
            cpn=$(card_port_name "${iface}")
            local first=1
            for mtu in 1500 9000; do
                lat="${REPORT_LAT[${iface}|${mtu}]:-NA}"
                local namecol=""
                [ ${first} -eq 1 ] && { namecol="${cpn}（延时）"; first=0; }
                echo "${namecol},TCP_RR MTU${mtu},\"${NETPERF_BIN_DIR}/netperf -t TCP_RR -H $(iface_ip ${subnet} 2) -l ${RR_DURATION} -- -r 1B\",,${lat}"
            done
        done
    } >> "$2"
}

generate_report() {
    log "=== 生成测试数据报告 ==="
    printf '\xEF\xBB\xBF' > "${REPORT_FILE}"
    { echo "性能测试数据记录完整"; echo "单向"; } >> "${REPORT_FILE}"
    gen_report_section UNI "${REPORT_FILE}"
    echo "双向" >> "${REPORT_FILE}"
    gen_report_section BI "${REPORT_FILE}"
    log "报告已生成: ${REPORT_FILE}"
}

generate_case_tables() {
    log "=== 生成按用例区分的矩阵结果表 ==="
    local out="${LOG_DIR}/按用例结果"
    mkdir -p "${out}"
    gen_bw_table() {
        local caseno=$1 name=$2 phase=$3 mtu=$4 dir=$5
        local csv="${CSV_FILE}" f="${out}/用例${caseno}_${name}_MTU${mtu}.csv"
        if [ "${dir}" = "uni" ]; then
            awk -F, -v cn="${caseno}" -v nm="${name}" -v mtu="${mtu}" -v phase="${phase}" -v threshold="${PASS_MBPS}" -v ratio="${PASS_RATIO}" -v nominal="${NOMINAL_MBPS}" '
                NR==1 {next} { gsub(/\r/, "") }
                $1==phase && $2==mtu { rows[$5]=1; cols[$4]=1; val[$5 SUBSEP $4]=$6; res[$5 SUBSEP $4]=$8; if ($8=="PASS") p++; else f++ }
                END {
                    printf "用例编号,%s\n用例名称,%s (MTU%s)\n判定标准,带宽 >= %s Mbps (标称 %s%% / %s Mbps)\n", cn, nm, mtu, threshold, ratio, nominal
                    PROCINFO["sorted_in"]="@ind_str_asc"; printf "包长B"; for (i in cols) printf ",%s", i; printf ",最小值,平均值,最大值,PASS数,FAIL数\n"
                    PROCINFO["sorted_in"]="@ind_num_asc"
                    for (sz in rows) {
                        printf "%s", sz; min=1e9; max=0; sum=0; pc=0; fc=0; n=0
                        PROCINFO["sorted_in"]="@ind_str_asc"
                        for (iface in cols) {
                            v=val[sz SUBSEP iface]; rc=res[sz SUBSEP iface]
                            if (v == "") { printf ",NA(NA)"; continue }
                            printf ",%s(%s)", v, rc
                            if (v+0 < min) min=v+0; if (v+0 > max) max=v+0; sum+=v+0; n++
                            if (rc=="PASS") pc++; else fc++
                        }
                        if (n==0) printf ",NA,NA,NA,0,0\n"; else printf ",%.1f,%.1f,%.1f,%d,%d\n", min, sum/n, max, pc, fc
                    }
                    printf "汇总,PASS=%d FAIL=%d\n", p+0, f+0
                }' "${csv}" > "${f}"
        else
            awk -F, -v cn="${caseno}" -v nm="${name}" -v mtu="${mtu}" -v phase="${phase}" -v threshold="${PASS_MBPS}" -v ratio="${PASS_RATIO}" -v nominal="${NOMINAL_MBPS}" '
                NR==1 {next} { gsub(/\r/, "") }
                $1==phase && $2==mtu { rows[$5]=1; cols[$4 SUBSEP $3]=1; val[$5 SUBSEP $4 SUBSEP $3]=$6; res[$5 SUBSEP $4 SUBSEP $3]=$8; if ($8=="PASS") p++; else f++ }
                END {
                    printf "用例编号,%s\n用例名称,%s (MTU%s, TX=本端发送 RX=对端发送)\n判定标准,带宽 >= %s Mbps (标称 %s%% / %s Mbps)\n", cn, nm, mtu, threshold, ratio, nominal
                    PROCINFO["sorted_in"]="@ind_str_asc"; printf "包长B"; for (k in cols) { split(k, h, SUBSEP); printf ",%s_%s", h[1], h[2] }; printf ",最小值,平均值,最大值,PASS数,FAIL数\n"
                    PROCINFO["sorted_in"]="@ind_num_asc"
                    for (sz in rows) {
                        printf "%s", sz; min=1e9; max=0; sum=0; pc=0; fc=0; n=0
                        PROCINFO["sorted_in"]="@ind_str_asc"
                        for (k in cols) {
                            split(k, kk, SUBSEP); v=val[sz SUBSEP kk[1] SUBSEP kk[2]]; rc=res[sz SUBSEP kk[1] SUBSEP kk[2]]
                            if (v == "") { printf ",NA(NA)"; continue }
                            printf ",%s(%s)", v, rc
                            if (v+0 < min) min=v+0; if (v+0 > max) max=v+0; sum+=v+0; n++
                            if (rc=="PASS") pc++; else fc++
                        }
                        if (n==0) printf ",NA,NA,NA,0,0\n"; else printf ",%.1f,%.1f,%.1f,%d,%d\n", min, sum/n, max, pc, fc
                    }
                    printf "汇总,PASS=%d FAIL=%d\n", p+0, f+0
                }' "${csv}" > "${f}"
        fi
    }
    gen_bw_table 02 "TCP单向" TCP_UNI 1500 uni
    gen_bw_table 03 "TCP单向" TCP_UNI 9000 uni
    gen_bw_table 05 "UDP单向" UDP_UNI 1500 uni
    gen_bw_table 06 "UDP单向" UDP_UNI 9000 uni
    gen_bw_table 08 "TCP双向" TCP_BI 1500 bi
    gen_bw_table 09 "TCP双向" TCP_BI 9000 bi
    gen_bw_table 11 "UDP双向" UDP_BI 1500 bi
    gen_bw_table 12 "UDP双向" UDP_BI 9000 bi
    gen_lat_table() {
        local caseno=$1 mtu=$2
        local f="${out}/用例${caseno}_延时TCP_RR_MTU${mtu}.csv"
        local dirn=$([ ${mtu} -eq 1500 ] && echo 09_LATENCY_MTU1500 || echo 10_LATENCY_MTU9000)
        {
            echo "用例编号,${caseno}"
            echo "用例名称,延时测试 (MTU${mtu}, TCP_RR 1B, 30s)"
            echo "判定标准,按用例记录延时指标；用例未规定数值门槛"
            echo "接口,MIN(us),MAX(us),MEAN(us),P50(us),P90(us),P99(us),P999(us),P9999(us),STDDEV(us),THROUGHPUT,THROUGHPUT_UNITS"
            local p iface
            for p in ${PORT_LIST}; do
                iface=${p%%:*}
                local logf="${LOG_DIR}/${dirn}/${iface}_rr.log"
                if [ -f "${logf}" ]; then
                    awk -F '[ ,]+' -v ifc="${iface}" 'NR>1 && $1 ~ /^[0-9]/ {
                        if (NF>=11) { print ifc","$1","$2","$3","$4","$5","$6","$7","$8","$9","$10","$11; exit }
                        else if (NF>=9) { print ifc","$1","$2","$3","$4","$5","$6",NA,NA,"$7","$8","$9; exit }
                        else { print ifc",NA,NA,NA,NA,NA,NA,NA,NA,NA,NA,NA"; exit }
                    }' "${logf}"
                else
                    echo "${iface},NA,NA,NA,NA,NA,NA,NA,NA,NA,NA,NA"
                fi
            done
        } > "${f}"
    }
    gen_lat_table 14 1500
    gen_lat_table 15 9000
}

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
        echo "===== 以太网卡性能测试汇总 (4口 RP1000) ====="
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
    [ ${fail} -eq 0 ] && return 0 || return 1
}

expand_cpu_list() {
    local part first last cpu
    IFS=',' read -ra parts <<< "$1"
    for part in "${parts[@]}"; do
        first=${part%-*}; last=${part#*-}
        for ((cpu=first;cpu<=last;cpu++)); do echo "$cpu"; done
    done
}

apply_irq_affinity_map() {
    local run_dir=$1 profile=$2 side=$3 p iface irq target effective index cpus_expr plist
    [ "$side" = peer ] && . "$profile"
    plist="$PORT_LIST"; [ "$side" = peer ] && plist="$REMOTE_PORT_LIST"
    [ "$(cat "$run_dir/00_PREP/irqbalance_before.txt")" = active ] && systemctl stop irqbalance || true
    printf 'iface|irq|requested_cpu|effective_cpu\n' > "$run_dir/00_PREP/irq_affinity_applied.tsv"
    for p in $plist; do
        iface=${p%%:*}; index=0
        cpus_expr="${PORT_IRQ_CPUS[$iface]:-}"
        [ "$side" = peer ] && cpus_expr="${PEER_PORT_IRQ_CPUS[$iface]:-}"
        mapfile -t cpus < <(expand_cpu_list "$cpus_expr")
        for irq in $(find "/sys/class/net/$iface/device/msi_irqs" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort -n); do
            target=${cpus[$((index % ${#cpus[@]}))]}
            printf '%s\n' "$target" > "/proc/irq/$irq/smp_affinity_list" || return 1
            effective=$(cat "/proc/irq/$irq/effective_affinity_list")
            printf '%s|%s|%s|%s\n' "$iface" "$irq" "$target" "$effective" >> "$run_dir/00_PREP/irq_affinity_applied.tsv"
            [ "$effective" = "$target" ] || return 1
            index=$((index+1))
        done
        [ "$index" -gt 0 ] || return 1
    done
}

pin_irq_to_cores() {
    apply_irq_affinity_map "$LOG_DIR" "$NIC_PERF_CONFIG" local || return 1
    { declare -f expand_cpu_list apply_irq_affinity_map; echo 'apply_irq_affinity_map "$1" "$2" peer'; } | ${SSH} bash -s -- "$REMOTE_RUN_DIR" "$NIC_PERF_CONFIG"
}

add_test_addresses() {
    local run_dir=$1 profile=$2 side=$3 p iface subnet suffix first index addr plist
    [ "$side" = peer ] && . "$profile"
    printf 'iface|address\n' > "$run_dir/00_PREP/addresses_added.tsv"
    suffix=$LOCAL_IP_SUFFIX; first=${UDP_LOCAL_FIRST:-1}; plist="$PORT_LIST"
    [ "$side" = peer ] && { suffix=$PEER_IP_SUFFIX; first=${UDP_PEER_FIRST:-101}; plist="$REMOTE_PORT_LIST"; }
    for p in $plist; do
        iface=${p%%:*}; subnet=${p##*:}
        for index in base $(seq 0 $(( ${UDP_FANOUT:-8} - 1 ))); do
            addr="192.168.$subnet.$suffix/24"
            [ "$index" = base ] || addr="192.168.$subnet.$((first+index*${UDP_ALIAS_STRIDE:-1}))/24"
            if ip -o -4 addr show dev "$iface" | awk '{print $4}' | grep -Fxq "$addr"; then echo "Address already present: $iface $addr" >&2; return 1; fi
            printf '%s|%s\n' "$iface" "$addr" >> "$run_dir/00_PREP/addresses_added.tsv"
            ip addr add "$addr" dev "$iface" || return 1
        done
    done
}

setup_cx6_ips() {
    add_test_addresses "$LOG_DIR" "$NIC_PERF_CONFIG" local || return 1
    { declare -f add_test_addresses; echo 'add_test_addresses "$1" "$2" peer'; } | ${SSH} bash -s -- "$REMOTE_RUN_DIR" "$NIC_PERF_CONFIG"
}

apply_cx6_ring() {
    local profile=$1 side=$2 p iface current plist
    [ "$side" = peer ] && . "$profile"
    plist="$PORT_LIST"; [ "$side" = peer ] && plist="$REMOTE_PORT_LIST"
    for p in $plist; do
        iface=${p%%:*}
        current=$(ethtool -g "$iface" | awk '/Current hardware settings:/ {c=1;next} c&&$1=="RX:" {r=$2} c&&$1=="TX:" {t=$2} END {print r"|"t}')
        if [ "$current" != "$RX_RING|$TX_RING" ]; then ethtool -G "$iface" rx "$RX_RING" tx "$TX_RING" || return 1; fi
        current=$(ethtool -g "$iface" | awk '/Current hardware settings:/ {c=1;next} c&&$1=="RX:" {r=$2} c&&$1=="TX:" {t=$2} END {print r"|"t}')
        [ "$current" = "$RX_RING|$TX_RING" ] || return 1
    done
}

setup_cx6_ring() {
    local peer_pid rc=0
    { declare -f apply_cx6_ring; echo 'apply_cx6_ring "$1" peer'; } | ${SSH} bash -s -- "$NIC_PERF_CONFIG" & peer_pid=$!
    apply_cx6_ring "$NIC_PERF_CONFIG" local || rc=1
    wait "$peer_pid" || rc=1
    return "$rc"
}

setup_cx6_firewall() {
    local p iface
    if systemctl is-active --quiet firewalld; then
        for p in ${PORT_LIST}; do iface=${p%%:*}; firewall-cmd --zone=trusted --add-interface="${iface}" >/dev/null || return 1; done
    fi
    ${SSH} bash -s -- "${NIC_PERF_CONFIG}" <<'REMOTE'
set -e
. "$1"
if systemctl is-active --quiet firewalld; then
  for p in $REMOTE_PORT_LIST; do iface=${p%%:*}; firewall-cmd --zone=trusted --add-interface="$iface" >/dev/null; done
fi
REMOTE
}

apply_test_rps() {
    local run_dir=$1 profile=$2 side=$3 p iface queue capture=0 mask oldmask oldcnt target effective plist
    [ "$side" = peer ] && . "$profile"
    [ "${ENABLE_RPS:-0}" = 1 ] || return 0
    plist="$PORT_LIST"; [ "$side" = peer ] && plist="$REMOTE_PORT_LIST"
    if [ ! -f "$run_dir/00_PREP/rps_before.tsv" ]; then
        capture=1
        printf 'iface|queue|mask|flow_cnt\n' > "$run_dir/00_PREP/rps_before.tsv"
        sysctl -n net.core.rps_sock_flow_entries > "$run_dir/00_PREP/rps_sock_flow_before.txt"
    fi
    if [ "$(sysctl -n net.core.rps_sock_flow_entries)" != "${RPS_SOCK_FLOW_ENTRIES:-262144}" ]; then
        sysctl -w "net.core.rps_sock_flow_entries=${RPS_SOCK_FLOW_ENTRIES:-262144}" >/dev/null || return 1
    fi
    for p in $plist; do
        iface=${p%%:*}
        if [ "$side" = peer ]; then target=${PEER_PORT_SERVER_CPUS[$iface]}; else target=${PORT_RPS_CPUS[$iface]:-${PORT_SERVER_CPUS[$iface]}}; fi
        mapfile -t rps_masks < <(python3 - "$target" "${RPS_PER_QUEUE:-0}" <<'PY'
import sys
cpus=[]
for item in sys.argv[1].split(','):
    a=[int(x) for x in item.split('-')]
    cpus.extend(range(a[0],a[-1]+1))
values=[1<<cpu for cpu in cpus] if sys.argv[2]=='1' else [sum(1<<cpu for cpu in cpus)]
for value in values:
    print(','.join('%08x' % ((value>>shift)&0xffffffff) for shift in range(352,-1,-32)))
PY
)
        for queue in /sys/class/net/$iface/queues/rx-*; do
            mask=${rps_masks[$(( ${queue##*-} % ${#rps_masks[@]} ))]}
            oldmask=$(cat "$queue/rps_cpus"); oldcnt=$(cat "$queue/rps_flow_cnt")
            [ "$capture" = 0 ] || printf '%s|%s|%s|%s\n' "$iface" "${queue##*/}" "$oldmask" "$oldcnt" >> "$run_dir/00_PREP/rps_before.tsv"
            printf '%s\n' "$mask" > "$queue/rps_cpus" || return 1
            printf '%s\n' "${RPS_FLOW_CNT:-1024}" > "$queue/rps_flow_cnt" || return 1
        done
    done
}

manage_cx6_steering() {
    local action=$1 p args=() peer_args=() local_command=() remote_command=() quoted peer_pid rc=0
    [ "${STEER_RX_FLOWS:-0}" = 1 ] || return 0
    for p in $PORT_LIST; do args+=(--port "${p%%:*}|${p##*:}"); done
    for p in $REMOTE_PORT_LIST; do peer_args+=(--port "${p%%:*}|${p##*:}"); done
    local_command=(python3 "${SCRIPT_DIR}/cx6_stream_worker.py" steering --action "$action" --run-dir "$LOG_DIR" \
        --source-first "$UDP_PEER_FIRST" --target-suffix "$LOCAL_IP_SUFFIX" --fanout "$UDP_FANOUT" \
        --alias-stride "${UDP_ALIAS_STRIDE:-1}" --queues "${RX_STEERING_QUEUES:-24}" "${args[@]}")
    remote_command=(python3 "${SCRIPT_DIR}/cx6_stream_worker.py" steering --action "$action" --run-dir "$REMOTE_RUN_DIR" \
        --source-first "$UDP_LOCAL_FIRST" --target-suffix "$PEER_IP_SUFFIX" --fanout "$UDP_FANOUT" \
        --alias-stride "${UDP_ALIAS_STRIDE:-1}" --queues "${RX_STEERING_QUEUES:-24}" "${peer_args[@]}")
    printf -v quoted '%q ' "${remote_command[@]}"
    ${SSH} "$quoted" < /dev/null & peer_pid=$!
    "${local_command[@]}" || rc=1
    wait "$peer_pid" || rc=1
    return "$rc"
}

manage_cx6_qdisc() {
    local action=$1 protocol=${2:-TCP_STREAM} size=${3:-2048} mtu=${4:-1500} streams=${5:-64} target_mbps=${6:-${UDP_QDISC_LIMIT_MBPS:-$UDP_TARGET_MBPS}} strict_udp=${7:-${QDISC_STRICT_UDP:-0}} p args=() peer_args=() local_command=() remote_command=() quoted peer_pid rc=0
    [ "${TUNE_QDISC:-0}" = 1 ] || return 0
    for p in $PORT_LIST; do args+=(--port "${p%%:*}|${p##*:}"); done
    for p in $REMOTE_PORT_LIST; do peer_args+=(--port "${p%%:*}|${p##*:}"); done
    local_command=(python3 "${SCRIPT_DIR}/cx6_stream_worker.py" qdisc --action "$action" --run-dir "$LOG_DIR" \
        --protocol "$protocol" --size "$size" --mtu "$mtu" --streams "$streams" --payload-mbps "$target_mbps" --pacing "${UDP_PACING_METHOD:-kernel}" --strict-udp "$strict_udp" --flow-limit "${QDISC_FLOW_LIMIT:-32768}" --limit "${QDISC_LIMIT:-262144}" --memory-limit "${QDISC_MEMORY_LIMIT:-134217728}" \
        --target-us "${QDISC_TARGET_US:-50000}" --interval-us "${QDISC_INTERVAL_US:-500000}" "${args[@]}")
    remote_command=(python3 "${SCRIPT_DIR}/cx6_stream_worker.py" qdisc --action "$action" --run-dir "$REMOTE_RUN_DIR" \
        --protocol "$protocol" --size "$size" --mtu "$mtu" --streams "$streams" --payload-mbps "$target_mbps" --pacing "${UDP_PACING_METHOD:-kernel}" --strict-udp "$strict_udp" --flow-limit "${QDISC_FLOW_LIMIT:-32768}" --limit "${QDISC_LIMIT:-262144}" --memory-limit "${QDISC_MEMORY_LIMIT:-134217728}" \
        --target-us "${QDISC_TARGET_US:-50000}" --interval-us "${QDISC_INTERVAL_US:-500000}" "${peer_args[@]}")
    printf -v quoted '%q ' "${remote_command[@]}"
    ${SSH} "$quoted" < /dev/null & peer_pid=$!
    "${local_command[@]}" || rc=1
    wait "$peer_pid" || rc=1
    return "$rc"
}

setup_cx6_neighbours() {
    [ "${STATIC_TEST_NEIGHBOURS:-0}" = 1 ] || return 0
    local p args=() peer_args=() remote_command=() quoted
    for p in $PORT_LIST; do args+=(--port "${p%%:*}|${p##*:}"); done
    for p in $REMOTE_PORT_LIST; do peer_args+=(--port "${p%%:*}|${p##*:}"); done
    python3 "${SCRIPT_DIR}/cx6_stream_worker.py" neighbours --action apply --run-dir "$LOG_DIR" \
        --target-suffix "$PEER_IP_SUFFIX" --target-first "${UDP_PEER_FIRST:-101}" --fanout "${UDP_FANOUT:-16}" --alias-stride "${UDP_ALIAS_STRIDE:-1}" "${args[@]}" || return 1
    remote_command=(python3 "${SCRIPT_DIR}/cx6_stream_worker.py" neighbours --action apply --run-dir "$REMOTE_RUN_DIR" \
        --target-suffix "$LOCAL_IP_SUFFIX" --target-first "${UDP_LOCAL_FIRST:-1}" --fanout "${UDP_FANOUT:-16}" --alias-stride "${UDP_ALIAS_STRIDE:-1}" "${peer_args[@]}")
    printf -v quoted '%q ' "${remote_command[@]}"
    ${SSH} "$quoted" < /dev/null
}

restore_cx6_neighbours() {
    python3 "${SCRIPT_DIR}/cx6_stream_worker.py" neighbours --action restore --run-dir "$LOG_DIR" || true
    ${SSH} "python3 '${SCRIPT_DIR}/cx6_stream_worker.py' neighbours --action restore --run-dir '$REMOTE_RUN_DIR'" < /dev/null || true
}

setup_cx6_rps() {
    apply_test_rps "$LOG_DIR" "$NIC_PERF_CONFIG" local || return 1
    { declare -f apply_test_rps; echo 'apply_test_rps "$1" "$2" peer'; } | ${SSH} bash -s -- "$REMOTE_RUN_DIR" "$NIC_PERF_CONFIG"
}

restore_test_rps() {
    local run_dir=$1 iface queue mask count current current_count verdict
    [ -f "$run_dir/00_PREP/rps_before.tsv" ] || return 0
    while IFS='|' read -r iface queue mask count; do
        [ "$iface" = iface ] && continue
        printf '%s\n' "$mask" > "/sys/class/net/$iface/queues/$queue/rps_cpus"
        printf '%s\n' "$count" > "/sys/class/net/$iface/queues/$queue/rps_flow_cnt"
        current=$(cat "/sys/class/net/$iface/queues/$queue/rps_cpus")
        current_count=$(cat "/sys/class/net/$iface/queues/$queue/rps_flow_cnt")
        verdict=RESTORED
        [ "$mask" = "$current" ] && [ "$count" = "$current_count" ] || verdict=MISMATCH
        printf '%s|%s|%s\n' "$iface" "$queue" "$verdict" >> "$run_dir/00_PREP/rps_restore.tsv"
    done < "$run_dir/00_PREP/rps_before.tsv"
    sysctl -w "net.core.rps_sock_flow_entries=$(cat "$run_dir/00_PREP/rps_sock_flow_before.txt")" >/dev/null
}

apply_test_xps() {
    local run_dir=$1 profile=$2 side=$3 p iface app_s srv_s irq_s plist capture=0 qname mask oldmask
    [ "$side" = peer ] && . "$profile"
    [ "${ENABLE_XPS:-0}" = 1 ] || return 0
    plist="$PORT_LIST"; [ "$side" = peer ] && plist="$REMOTE_PORT_LIST"
    if [ ! -f "$run_dir/00_PREP/xps_before.tsv" ]; then
        capture=1
        printf 'iface|queue|mask\n' > "$run_dir/00_PREP/xps_before.tsv"
    fi
    for p in $plist; do
        iface=${p%%:*}
        if [ "$side" = peer ]; then
            app_s="${PEER_PORT_APP_CPUS[$iface]}"
            srv_s="${PEER_PORT_SERVER_CPUS[$iface]}"
            irq_s="${PEER_PORT_IRQ_CPUS[$iface]}"
        else
            app_s="${PORT_APP_CPUS[$iface]}"
            srv_s="${PORT_SERVER_CPUS[$iface]}"
            irq_s="${PORT_IRQ_CPUS[$iface]}"
        fi
        while IFS='|' read -r qname mask; do
            oldmask=$(cat "/sys/class/net/$iface/queues/$qname/xps_cpus")
            [ "$capture" = 0 ] || printf '%s|%s|%s\n' "$iface" "$qname" "$oldmask" >> "$run_dir/00_PREP/xps_before.tsv"
            printf '%s\n' "$mask" > "/sys/class/net/$iface/queues/$qname/xps_cpus" || return 1
        done < <(python3 - "$app_s" "$srv_s" "$irq_s" "$iface" "${ENABLE_XPS_APP_BASE:-0}" <<'PY'
import sys, glob, os
app_s, srv_s, irq_s, iface, app_base = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5])
def parse(s):
    out = []
    for part in s.split(','):
        if not part:
            continue
        if '-' in part:
            a, b = map(int, part.split('-'))
            out.extend(range(a, b + 1))
        else:
            out.append(int(part))
    return out
app, srv, irq = parse(app_s), parse(srv_s), parse(irq_s)
qpaths = sorted(glob.glob(f'/sys/class/net/{iface}/queues/tx-*'), key=lambda p: int(p.rsplit('-', 1)[1]))
sample = open(os.path.join(qpaths[0], 'xps_cpus')).read().strip()
nwords = len(sample.split(','))
ncpus = nwords * 32
assigned = {}
used_cpus = set()
idx = app_base % len(qpaths)
for group in (app, srv, irq):
    for c in group:
        if c not in used_cpus and len(assigned) < len(qpaths):
            while idx in assigned:
                idx = (idx + 1) % len(qpaths)
            assigned.setdefault(idx, []).append(c)
            used_cpus.add(c)
            idx = (idx + 1) % len(qpaths)
rem_q = [i for i in range(len(qpaths)) if i not in assigned] or list(range(len(qpaths)))
r_i = 0
for c in range(ncpus):
    if c not in used_cpus:
        assigned.setdefault(rem_q[r_i % len(rem_q)], []).append(c)
        r_i += 1
for qi, qp in enumerate(qpaths):
    val = 0
    for c in assigned.get(qi, ()):
        val |= (1 << c)
    mask = ','.join('%08x' % ((val >> (32 * w)) & 0xffffffff) for w in range(nwords - 1, -1, -1))
    print(f'{os.path.basename(qp)}|{mask}')
PY
)
    done
}

setup_cx6_xps() {
    apply_test_xps "$LOG_DIR" "$NIC_PERF_CONFIG" local || return 1
    { declare -f apply_test_xps; echo 'apply_test_xps "$1" "$2" peer'; } | ${SSH} bash -s -- "$REMOTE_RUN_DIR" "$NIC_PERF_CONFIG"
}

restore_test_xps() {
    local run_dir=$1 iface queue mask current verdict
    [ -f "$run_dir/00_PREP/xps_before.tsv" ] || return 0
    while IFS='|' read -r iface queue mask; do
        [ "$iface" = iface ] && continue
        printf '%s\n' "$mask" > "/sys/class/net/$iface/queues/$queue/xps_cpus"
        current=$(cat "/sys/class/net/$iface/queues/$queue/xps_cpus")
        verdict=RESTORED
        [ "$mask" = "$current" ] || verdict=MISMATCH
        printf '%s|%s|%s\n' "$iface" "$queue" "$verdict" >> "$run_dir/00_PREP/xps_restore.tsv"
    done < "$run_dir/00_PREP/xps_before.tsv"
}

apply_test_notrack() {
    local run_dir=$1 profile=$2 side=$3 table p iface subnet plist
    [ "$side" = peer ] && . "$profile"
    [ "${BYPASS_CONNTRACK:-0}" = 1 ] || return 0
    command -v nft >/dev/null || return 1
    plist="$PORT_LIST"; [ "$side" = peer ] && plist="$REMOTE_PORT_LIST"
    table="cx6_${run_dir##*/}"
    if nft list table inet "$table" >/dev/null 2>&1; then return 1; fi
    printf '%s\n' "$table" > "$run_dir/00_PREP/notrack_table.txt"
    nft add table inet "$table" || return 1
    nft add chain inet "$table" prerouting '{ type filter hook prerouting priority -450; policy accept; }' || return 1
    nft add chain inet "$table" output '{ type filter hook output priority -450; policy accept; }' || return 1
    for p in $plist; do
        iface=${p%%:*}; subnet=${p##*:}
        nft add rule inet "$table" prerouting iifname "$iface" ip saddr "192.168.$subnet.0/24" ip daddr "192.168.$subnet.0/24" counter notrack || return 1
        nft add rule inet "$table" output oifname "$iface" ip saddr "192.168.$subnet.0/24" ip daddr "192.168.$subnet.0/24" counter notrack || return 1
    done
    nft list table inet "$table" > "$run_dir/00_PREP/notrack_rules_applied.txt"
    if [ "${FAST_TEST_FILTER:-0}" = 1 ] && nft list table inet firewalld >/dev/null 2>&1; then
        for p in $plist; do
            iface=${p%%:*}; subnet=${p##*:}
            nft insert rule inet firewalld filter_INPUT iifname "$iface" ip saddr "192.168.$subnet.0/24" ip daddr "192.168.$subnet.0/24" counter accept comment "$table" || return 1
            nft insert rule inet firewalld filter_OUTPUT oifname "$iface" ip saddr "192.168.$subnet.0/24" ip daddr "192.168.$subnet.0/24" counter accept comment "$table" || return 1
        done
        for chain in filter_INPUT filter_OUTPUT; do
            nft -a list chain inet firewalld "$chain" | grep -F "comment \"$table\"" | awk -v c="$chain" '{print c"|"$NF}' >> "$run_dir/00_PREP/fast_filter_handles.tsv"
        done
    fi
}

setup_cx6_notrack() {
    apply_test_notrack "$LOG_DIR" "$NIC_PERF_CONFIG" local || return 1
    { declare -f apply_test_notrack; echo 'apply_test_notrack "$1" "$2" peer'; } | ${SSH} bash -s -- "$REMOTE_RUN_DIR" "$NIC_PERF_CONFIG"
}

remove_test_notrack() {
    local run_dir=$1 table chain handle
    [ -f "$run_dir/00_PREP/notrack_table.txt" ] || return 0
    table=$(cat "$run_dir/00_PREP/notrack_table.txt")
    [[ "$table" == cx6_nic_perf_logs_* ]] || return 1
    nft list table inet "$table" > "$run_dir/00_PREP/notrack_counters_after.txt" 2>&1 || true
    if [ -f "$run_dir/00_PREP/fast_filter_handles.tsv" ]; then
        while IFS='|' read -r chain handle; do
            nft -a list chain inet firewalld "$chain" | grep -F "comment \"$table\"" >> "$run_dir/00_PREP/fast_filter_counters_after.txt"
            if nft -a list chain inet firewalld "$chain" | grep -E "# handle ${handle}$" | grep -Fq "comment \"$table\""; then
                nft delete rule inet firewalld "$chain" handle "$handle" || true
            fi
        done < "$run_dir/00_PREP/fast_filter_handles.tsv"
    fi
    nft delete table inet "$table" 2>/dev/null || true
    if nft list table inet "$table" >/dev/null 2>&1; then
        echo MISMATCH > "$run_dir/00_PREP/notrack_restore.txt"
    else
        echo RESTORED > "$run_dir/00_PREP/notrack_restore.txt"
    fi
}

apply_cx6_sysctls() {
    sysctl -w "net.core.rmem_max=${SYSCTL_RMEM_MAX}" >/dev/null
    sysctl -w "net.core.wmem_max=${SYSCTL_WMEM_MAX}" >/dev/null
    sysctl -w "net.core.rmem_default=${SYSCTL_RMEM_DEFAULT}" >/dev/null
    sysctl -w "net.core.wmem_default=${SYSCTL_WMEM_DEFAULT}" >/dev/null
    sysctl -w "net.ipv4.tcp_rmem=${SYSCTL_TCP_RMEM}" >/dev/null
    sysctl -w "net.ipv4.tcp_wmem=${SYSCTL_TCP_WMEM}" >/dev/null
    sysctl -w "net.core.netdev_max_backlog=${SYSCTL_NETDEV_MAX_BACKLOG}" >/dev/null
    sysctl -w "net.core.netdev_budget=${SYSCTL_NETDEV_BUDGET:-1200}" >/dev/null
    sysctl -w "net.core.netdev_budget_usecs=${SYSCTL_NETDEV_BUDGET_USECS:-8000}" >/dev/null
    sysctl -w "net.core.somaxconn=${SYSCTL_SOMAXCONN}" >/dev/null
    sysctl -w "net.ipv4.udp_rmem_min=${SYSCTL_UDP_RMEM_MIN}" >/dev/null
    sysctl -w "net.ipv4.udp_wmem_min=${SYSCTL_UDP_WMEM_MIN}" >/dev/null
    sysctl -w "net.ipv4.ip_no_pmtu_disc=${SYSCTL_IP_NO_PMTU_DISC}" >/dev/null
    sysctl -w "net.ipv4.ipfrag_high_thresh=${SYSCTL_IPFRAG_HIGH_THRESH:-268435456}" >/dev/null
    sysctl -w "net.ipv4.ipfrag_low_thresh=${SYSCTL_IPFRAG_LOW_THRESH:-201326592}" >/dev/null
    sysctl -w "net.ipv4.ipfrag_max_dist=${SYSCTL_IPFRAG_MAX_DIST:-0}" >/dev/null
    sysctl -w "net.ipv4.ipfrag_time=${SYSCTL_IPFRAG_TIME:-1}" >/dev/null
    ${SSH} bash -s -- "${NIC_PERF_CONFIG}" <<'REMOTE'
set -e
. "$1"
sysctl -w "net.core.rmem_max=$SYSCTL_RMEM_MAX" >/dev/null
sysctl -w "net.core.wmem_max=$SYSCTL_WMEM_MAX" >/dev/null
sysctl -w "net.core.rmem_default=$SYSCTL_RMEM_DEFAULT" >/dev/null
sysctl -w "net.core.wmem_default=$SYSCTL_WMEM_DEFAULT" >/dev/null
sysctl -w "net.ipv4.tcp_rmem=$SYSCTL_TCP_RMEM" >/dev/null
sysctl -w "net.ipv4.tcp_wmem=$SYSCTL_TCP_WMEM" >/dev/null
sysctl -w "net.core.netdev_max_backlog=$SYSCTL_NETDEV_MAX_BACKLOG" >/dev/null
sysctl -w "net.core.netdev_budget=${SYSCTL_NETDEV_BUDGET:-1200}" >/dev/null
sysctl -w "net.core.netdev_budget_usecs=${SYSCTL_NETDEV_BUDGET_USECS:-8000}" >/dev/null
sysctl -w "net.core.somaxconn=$SYSCTL_SOMAXCONN" >/dev/null
sysctl -w "net.ipv4.udp_rmem_min=$SYSCTL_UDP_RMEM_MIN" >/dev/null
sysctl -w "net.ipv4.udp_wmem_min=$SYSCTL_UDP_WMEM_MIN" >/dev/null
sysctl -w "net.ipv4.ip_no_pmtu_disc=$SYSCTL_IP_NO_PMTU_DISC" >/dev/null
sysctl -w "net.ipv4.ipfrag_high_thresh=${SYSCTL_IPFRAG_HIGH_THRESH:-268435456}" >/dev/null
sysctl -w "net.ipv4.ipfrag_low_thresh=${SYSCTL_IPFRAG_LOW_THRESH:-201326592}" >/dev/null
sysctl -w "net.ipv4.ipfrag_max_dist=${SYSCTL_IPFRAG_MAX_DIST:-0}" >/dev/null
sysctl -w "net.ipv4.ipfrag_time=${SYSCTL_IPFRAG_TIME:-1}" >/dev/null
REMOTE
}

manage_cx6_namespaces() {
    local operation=$1 mtu=${2:-1500} p args=() peer_args=()
    [ "${ISOLATE_PORT_NETNS:-0}" = 1 ] || return 0
    for p in $PORT_LIST; do args+=(--port "${p/:/|}"); done
    for p in $REMOTE_PORT_LIST; do peer_args+=(--port "${p/:/|}"); done
    python3 "${SCRIPT_DIR}/cx6_stream_worker.py" namespace --action "$operation" --run-dir "$LOG_DIR" --prefix "${NETNS_PREFIX:-wx10g4p_}" --link-type "${PORT_NAMESPACE_LINK_TYPE:-ipvlan}" --mtu "$mtu" "${args[@]}" || return 1
    local command=(python3 "${SCRIPT_DIR}/cx6_stream_worker.py" namespace --action "$operation" --run-dir "$REMOTE_RUN_DIR" --prefix "${NETNS_PREFIX:-wx10g4p_}" --link-type "${PORT_NAMESPACE_LINK_TYPE:-ipvlan}" --mtu "$mtu" "${peer_args[@]}") quoted
    printf -v quoted '%q ' "${command[@]}"
    ${SSH} "$quoted" || return 1
}

setup_cx6_netserver() {
    local p iface port cpus node pid prefix=()
    apply_cx6_sysctls || return 1
    manage_cx6_namespaces apply || return 1
    [ "${ISOLATE_PORT_NETNS:-0}" != 1 ] || ACTIVE_NETNS_PREFIX=${NETNS_PREFIX:-wx10g4p_}
    : > "${SERVER_PIDS_FILE}"
    for p in ${PORT_LIST}; do
        iface=${p%%:*}; port=${PORT_NETSERVER_PORT[$iface]}; cpus=${PORT_SERVER_CPUS[$iface]}; node=${PORT_NETSERVER_NODE[$iface]:-${PORT_NETPERF_NODE[$iface]}}
        if ss -ltnH | awk '{print $4}' | grep -Eq "[:.]${port}$"; then err "本端端口 ${port} 已占用"; return 1; fi
        prefix=(); [ -z "${ACTIVE_NETNS_PREFIX:-}" ] || prefix=(ip netns exec "${ACTIVE_NETNS_PREFIX}${iface}")
        "${prefix[@]}" numactl --physcpubind="${cpus}" --membind="${node}" "${NETPERF_BIN_DIR}/netserver" -D -4 -p "${port}" > "${LOG_DIR}/00_PREP/netserver_${iface}.log" 2>&1 < /dev/null &
        pid=$!; printf '%s|%s|%s\n' "${pid}" "${port}" "${iface}" >> "${SERVER_PIDS_FILE}"
        sleep 0.15; kill -0 "${pid}" 2>/dev/null || { err "本端 netserver 启动失败: ${iface}:${port}"; return 1; }
    done
    ${SSH} bash -s -- "${REMOTE_RUN_DIR}" "${NIC_PERF_CONFIG}" <<'REMOTE'
set -e
run_dir="$1"; profile="$2"; . "$profile"; prep="$run_dir/00_PREP"
mkdir -p "$prep"; : > "$prep/netserver.pids"
sysctl -w net.ipv4.ip_no_pmtu_disc=1 >/dev/null
for p in $REMOTE_PORT_LIST; do
  iface=${p%%:*}; port=${PEER_PORT_NETSERVER_PORT[$iface]}; cpus=${PEER_PORT_SERVER_CPUS[$iface]}; node=${PEER_PORT_NETSERVER_NODE[$iface]:-${PEER_PORT_NETPERF_NODE[$iface]}}
  if ss -ltnH | awk '{print $4}' | grep -Eq "[:.]${port}$"; then echo "peer port busy: $port"; exit 44; fi
  prefix=(); [ "${ISOLATE_PORT_NETNS:-0}" != 1 ] || prefix=(ip netns exec "${NETNS_PREFIX:-wx10g4p_}${iface}")
  nohup "${prefix[@]}" numactl --physcpubind="$cpus" --membind="$node" "$NETPERF_BIN_DIR/netserver" -D -4 -p "$port" > "$prep/netserver_${iface}.log" 2>&1 < /dev/null &
  pid=$!; printf '%s|%s|%s\n' "$pid" "$port" "$iface" >> "$prep/netserver.pids"
  sleep 0.15; kill -0 "$pid"
done
REMOTE
}

usage() {
    echo "用法: bash $0 {auto|smoke|all|probe|tcp_uni|udp_uni|tcp_bi|udp_bi|latency|logcheck}"
    exit 1
}

cleanup_on_signal() {
    warn "收到中断信号，清理作业并恢复网络配置"
    local pid
    for pid in $(jobs -pr); do kill "${pid}" 2>/dev/null || true; done
    restore_system
    exit 130
}

cleanup_on_exit() {
    local code=$?
    trap - EXIT
    [ "${RESTORE_ARMED:-0}" != 1 ] || restore_system
    exit "$code"
}

main() {
    local mode="${1:-auto}" summary_rc=0
    if [ "${mode}" = auto ]; then
        bash "${BASH_SOURCE[0]}" smoke || return $?
        bash "${BASH_SOURCE[0]}" all
        return $?
    fi
    case "${mode}" in
        smoke) TEST_DURATION=${SMOKE_DURATION}; RR_DURATION=3; TCP_SIZES="32768"; UDP_SIZES="2048 65507";;
        all|probe|tcp_uni|udp_uni|tcp_bi|udp_bi|udp_1500|latency|logcheck) ;;
        *) usage;;
    esac
    init_log_dir
    trap cleanup_on_signal INT TERM
    log "===== RP1000 10GbE 四口以太网卡性能测试开始 mode=${mode} ====="
    log "日志目录: ${LOG_DIR}"
    check_dependencies
    save_system_state || { err "系统状态快照失败"; return 1; }
    save_cx6_state || { err "双端配置快照失败"; return 1; }
    RESTORE_ARMED=1
    trap cleanup_on_exit EXIT
    pin_irq_to_cores || { err "IRQ 绑定失败"; restore_system; return 1; }
    setup_cx6_ips || { err "测试地址配置失败"; restore_system; return 1; }
    setup_cx6_firewall || { err "测试接口临时放行失败"; restore_system; return 1; }
    setup_cx6_notrack || { err "测试流量 conntrack 配置失败"; restore_system; return 1; }
    setup_cx6_ring || { err "网卡 ring 调优失败"; restore_system; return 1; }
    apply_txgbe_stream_tuning || { err "txgbe 调优失败"; restore_system; return 1; }
    local p subnet
    for p in ${PORT_LIST}; do
        subnet=${p##*:}
        ping -c 1 -W 1 -I "$(iface_ip "${subnet}" 1)" "$(iface_ip "${subnet}" 2)" >/dev/null 2>&1 || { err "端口 ${p} ping 失败"; restore_system; return 1; }
    done
    setup_cx6_neighbours || { err "测试邻居项配置失败"; restore_system; return 1; }
    setup_cx6_netserver || { err "netserver 启动失败"; restore_system; return 1; }
    collect_ethtool_stats before "${LOG_DIR}/00_PREP"
    dmesg -T > "${LOG_DIR}/00_PREP/dmesg_before_local.log" 2>&1 || dmesg > "${LOG_DIR}/00_PREP/dmesg_before_local.log" 2>&1 || true
    cp /var/log/messages "${LOG_DIR}/00_PREP/messages_before_local.log" 2>/dev/null || cp /var/log/syslog "${LOG_DIR}/00_PREP/messages_before_local.log" 2>/dev/null || true
    printf 'SKIPPED_BY_USER_SCOPE: IPMI/BMC excluded\n' > "${LOG_DIR}/00_PREP/sel_before_local.log"
    ${SSH} 'dmesg -T 2>/dev/null || dmesg' > "${LOG_DIR}/00_PREP/dmesg_before_peer.log" 2>&1 || true
    ${SSH} 'cat /var/log/messages 2>/dev/null || cat /var/log/syslog 2>/dev/null' > "${LOG_DIR}/00_PREP/messages_before_peer.log" 2>&1 || true
    printf 'SKIPPED_BY_USER_SCOPE: IPMI/BMC excluded\n' > "${LOG_DIR}/00_PREP/sel_before_peer.log"
    case "${mode}" in
        smoke)
            PHASES_RUN="smoke"
            phase_stream_uni TCP_STREAM 1500 00_SMOKE_TCP_UNI
            phase_stream_uni UDP_STREAM 1500 00_SMOKE_UDP_UNI
            phase_stream_bi TCP_STREAM 1500 00_SMOKE_TCP_BI
            phase_stream_bi UDP_STREAM 1500 00_SMOKE_UDP_BI
            phase_stream_bi UDP_STREAM 9000 00_SMOKE_UDP_BI_9000
            ;;
        probe)
            PHASES_RUN="probe"
            TEST_DURATION=${PROBE_DURATION:-6}
            UDP_SIZES="${PROBE_UDP_SIZES:-2048 65507}"
            [ "${PROBE_ONLY_BI:-0}" = 1 ] || phase_stream_uni UDP_STREAM "${PROBE_MTU:-1500}" 00_PROBE_UDP_UNI
            phase_stream_bi UDP_STREAM "${PROBE_MTU:-1500}" 00_PROBE_UDP_BI
            if [ "${PROBE_ALSO_9000:-1}" = 1 ]; then
                UDP_SIZES="2048"
                phase_stream_uni UDP_STREAM 9000 00_PROBE_UDP_UNI_9000
                phase_stream_bi UDP_STREAM 9000 00_PROBE_UDP_BI_9000
            fi
            phase_logcheck
            ;;
        all)
            PHASES_RUN="tcp_uni udp_uni tcp_bi udp_bi latency logcheck"
            phase_stream_uni TCP_STREAM 1500 01_TCP_UNI_MTU1500
            phase_stream_uni TCP_STREAM 9000 02_TCP_UNI_MTU9000
            phase_stream_uni UDP_STREAM 1500 03_UDP_UNI_MTU1500
            phase_stream_uni UDP_STREAM 9000 04_UDP_UNI_MTU9000
            phase_stream_bi TCP_STREAM 1500 05_TCP_BI_MTU1500
            phase_stream_bi TCP_STREAM 9000 06_TCP_BI_MTU9000
            phase_stream_bi UDP_STREAM 1500 07_UDP_BI_MTU1500
            phase_stream_bi UDP_STREAM 9000 08_UDP_BI_MTU9000
            phase_latency 1500 09_LATENCY_MTU1500
            phase_latency 9000 10_LATENCY_MTU9000
            phase_logcheck
            generate_report
            generate_case_tables
            ;;
        tcp_uni) PHASES_RUN="tcp_uni"; phase_stream_uni TCP_STREAM 1500 01_TCP_UNI_MTU1500; phase_stream_uni TCP_STREAM 9000 02_TCP_UNI_MTU9000;;
        udp_uni) PHASES_RUN="udp_uni"; phase_stream_uni UDP_STREAM 1500 03_UDP_UNI_MTU1500; phase_stream_uni UDP_STREAM 9000 04_UDP_UNI_MTU9000;;
        tcp_bi) PHASES_RUN="tcp_bi"; phase_stream_bi TCP_STREAM 1500 05_TCP_BI_MTU1500; phase_stream_bi TCP_STREAM 9000 06_TCP_BI_MTU9000;;
        udp_bi) PHASES_RUN="udp_bi"; phase_stream_bi UDP_STREAM 1500 07_UDP_BI_MTU1500; phase_stream_bi UDP_STREAM 9000 08_UDP_BI_MTU9000;;
        udp_1500) PHASES_RUN="udp_1500"; phase_stream_uni UDP_STREAM 1500 03_UDP_UNI_MTU1500; phase_stream_bi UDP_STREAM 1500 07_UDP_BI_MTU1500;;
        latency) PHASES_RUN="latency"; phase_latency 1500 09_LATENCY_MTU1500; phase_latency 9000 10_LATENCY_MTU9000;;
        logcheck) PHASES_RUN="logcheck"; phase_logcheck;;
    esac
    case "$mode" in tcp_uni|udp_uni|tcp_bi|udp_bi|udp_1500|smoke) phase_logcheck;; esac
    generate_summary || summary_rc=$?
    restore_system
    return "${summary_rc}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
    exit $?
fi
