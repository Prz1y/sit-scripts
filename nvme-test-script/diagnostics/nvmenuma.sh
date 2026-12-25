#!/bin/bash

echo "Mapping NVMe block devices to PCI BDF and NUMA Node:"
echo "---------------------------------------------------"

for dev in /sys/block/nvme*; do
    if [[ -d "$dev" ]]; then
        device_name=$(basename $dev)
        
        # 获取完整的设备物理路径
        full_path=$(readlink -f "$dev/device" 2>/dev/null)
        if [[ $? -ne 0 || -z "$full_path" ]]; then
            echo "Block Device: /dev/$device_name -> Error: Cannot resolve device path"
            continue
        fi
        
        # 提取路径中所有的 BDF 地址，用空格分隔，并通过管道将结果传递给 tail
        bdf=$(echo "$full_path" | grep -o '[0-9a-fA-F]\{4\}:[0-9a-fA-F]\{2\}:[0-9a-fA-F]\{2\}\.[0-9a-fA-F]' | tail -n 1)
        
        if [[ -z "$bdf" ]]; then
            echo "Block Device: /dev/$device_name -> PCI BDF: Not Found -> NUMA Node: ?"
            continue
        fi
        
        numa_node_file="/sys/bus/pci/devices/$bdf/numa_node"
        
        if [[ -f "$numa_node_file" ]]; then
            numa_node=$(cat "$numa_node_file")
            echo "Block Device: /dev/$device_name -> PCI BDF: $bdf -> NUMA Node: $numa_node"
        else
            echo "Block Device: /dev/$device_name -> PCI BDF: $bdf -> NUMA Node: File not found ($numa_node_file)"
        fi
    fi
done