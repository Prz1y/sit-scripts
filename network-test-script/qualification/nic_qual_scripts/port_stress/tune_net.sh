#!/bin/bash
# tune_net.sh - apply NIC/network tuning from nic_perf_test.sh optimize_system()
# Usage: bash tune_net.sh [iface ...]   (default: ens4f0 ens4f1 ens5f0 ens5f1 ens6f0 ens6f1)
set -u

IFACES=("${@:-ens4f0 ens4f1 ens5f0 ens5f1 ens6f0 ens6f1}")
[ "${#IFACES[@]}" -eq 1 ] && IFACES=(${IFACES[0]})

echo "== tuning ifaces: ${IFACES[*]} =="

echo "-- kernel net params --"
sysctl -w net.core.rmem_max=67108864
sysctl -w net.core.wmem_max=67108864
sysctl -w net.core.rmem_default=4194304
sysctl -w net.core.wmem_default=4194304
sysctl -w 'net.ipv4.tcp_rmem=4096 2097152 67108864'
sysctl -w 'net.ipv4.tcp_wmem=4096 2097152 67108864'
sysctl -w net.core.netdev_max_backlog=262144
sysctl -w net.core.somaxconn=65536
sysctl -w net.ipv4.tcp_mtu_probing=1
sysctl -w net.core.optmem_max=4194304
sysctl -w net.ipv4.tcp_no_metrics_save=1
sysctl -w net.ipv4.tcp_tw_reuse=1
sysctl -w net.ipv4.tcp_fin_timeout=15
sysctl -w net.ipv4.udp_rmem_min=8192
sysctl -w net.ipv4.udp_wmem_min=8192
sysctl -w net.core.busy_poll=50
sysctl -w net.core.busy_read=50

echo "-- NIC params (ring/offload/coalesce) --"
local_ifaces=()
# expand ranges like ens4f0 into real present ifaces
for p in "${IFACES[@]}"; do
    if [ -d "/sys/class/net/${p}" ]; then
        local_ifaces+=("${p}")
    else
        echo "  WARN: ${p} not present, skipped"
    fi
done

for iface in "${local_ifaces[@]}"; do
    ethtool -G "$iface" rx 8192 tx 8192 2>/dev/null && echo "  $iface: ring rx/tx 8192"
    ethtool -K "$iface" generic-receive-offload on 2>/dev/null
    ethtool -K "$iface" tcp-segmentation-offload on 2>/dev/null
    ethtool -K "$iface" generic-segmentation-offload on 2>/dev/null
    ethtool -C "$iface" rx-usecs 64 tx-usecs 64 rx-frames 64 tx-frames 64 2>/dev/null && echo "  $iface: coalesce 64us/64frames"
done

echo "DONE"
