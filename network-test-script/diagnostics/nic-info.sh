#!/bin/bash
# 输出所有网卡的BDF、NUMA节点和IP地址

for iface in $(ls /sys/class/net | grep -v lo); do
  if [[ -e /sys/class/net/$iface/device ]]; then
    bdf=$(basename $(readlink /sys/class/net/$iface/device))
    numa=$(cat /sys/class/net/$iface/device/numa_node)
    ip=$(ip -4 addr show $iface | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -n1)
    echo "$iface: BDF=$bdf, NUMA=$numa, IP=$ip"
  fi
done
