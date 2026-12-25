#!/bin/bash
#***********************************************************
# Author:zhouq32@chinatelecom.cn
# FIXED VERSION: Safe CPU core binding for SPDK perf tests
# Fixes: proper cpulist parsing, safe hex mask generation, capacity validation
#***********************************************************

CPWD=$(cd $(dirname $0);pwd)
IS_SPDK_SEQWRITE_PRECONDITION=false
IS_SPDK_RANDWRITE_PRECONDITION=false
IS_SPDK_ONE_CORE_BAND_TEST=false
IS_SPDK_ONE_CORE_RANDREAD_LAT_TEST=false
IS_SPDK_ONE_CORE_RANDWRITE_LAT_TEST=false
IS_SPDK_ONE_CORE_RANDREAD_TEST=false
IS_SPDK_ONE_CORE_RANDWRITE_TEST=false
IS_SPDK_TWO_CORES_RANDREAD_TEST=false
IS_SPDK_TWO_CORES_RANDWRITE_TEST=false
IS_SPDK_FOUR_CORES_RANDREAD_TEST=false
IS_SPDK_FOUR_CORES_RANDWRITE_TEST=false
IS_SPDK_EIGHT_CORES_RANDREAD_TEST=false
IS_SPDK_EIGHT_CORES_RANDWRITE_TEST=false

# --- 硬编码 SPDK 工具路径 ---
spdk_perf="/root/spdk/build/bin/spdk_nvme_perf"

if [ ! -x "$spdk_perf" ]; then
    echo "错误：在 $spdk_perf 未找到可执行文件，请确认编译是否成功。"
    exit 1
fi

usage(){
    echo "$0 [h] [s] [r] [-w] [-l] [-a] [-b] [-c] [d] [e] [f] [g] [j] [k] [-q <iodepth>] [-t <runtime>]"
    echo "-h usage"
    echo "-s -q <iodepth> -t <runtime> spdk perf 128k sequential write precondition with binding 1 core per nvme bdf"
    echo "-r -q <iodepth> -t <runtime> spdk perf 4k randwrite precondition with binding 4 cores per nvme bdf"
    echo "-w -q <iodepth> -t <runtime> spdk perf 128k bandwidth test with binding 1 core per nvme bdf"
    echo "-l -q <iodepth> -t <runtime> spdk perf 4k randread latency test with binding 1 core per nvme bdf"
    echo "-a -q <iodepth> -t <runtime> spdk perf 4k randwrite latency test with binding 1 core per nvme bdf"
    echo "-b -q <iodepth> -t <runtime> spdk perf 4k randread iops test with binding 1 core per nvme bdf"
    echo "-c -q <iodepth> -t <runtime> spdk perf 4k randwrite iops test with binding 1 core per nvme bdf"
    echo "-d -q <iodepth> -t <runtime> spdk perf 4k randread iops test with binding 2 cores per nvme bdf"
    echo "-e -q <iodepth> -t <runtime> spdk perf 4k randwrite iops test with binding 2 cores per nvme bdf"
    echo "-f -q <iodepth> -t <runtime> spdk perf 4k randread iops test with binding 4 cores per nvme bdf"
    echo "-g -q <iodepth> -t <runtime> spdk perf 4k randwrite iops test with binding 4 cores per nvme bdf"
    echo "-j -q <iodepth> -t <runtime> spdk perf 4k randread iops test with binding 8 cores per nvme bdf"
    echo "-k -q <iodepth> -t <runtime> spdk perf 4k randwrite iops test with binding 8 cores per nvme bdf"
}

check_tool_installed()
{
    cmds="python3"
    for cmd in $cmds;do
        if ! which $cmd &> /dev/null;then
            echo "You must install python3"
            exit 1
        fi
    done
}

#******************************************
# Setup hugepages for SPDK
#******************************************
setup_hugepages()
{
    echo "========================================="
    echo "Setting up hugepages for SPDK..."
    echo "========================================="
    
    # Clear kernel caches and drop buffers to free up memory
    echo "Clearing kernel caches and buffers..."
    sync
    echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true
    sleep 1
    
    # Get number of NUMA nodes
    num_nodes=$(ls -d /sys/devices/system/node/node* 2>/dev/null | wc -l)
    if [ $num_nodes -eq 0 ]; then
        num_nodes=1
    fi
    
    echo "Detected $num_nodes NUMA nodes"
    
    # First, unmount hugetlbfs to ensure clean state
    echo "Unmounting existing hugetlbfs if present..."
    umount /mnt/huge 2>/dev/null || true
    sleep 1
    
    # Reset all hugepages to 0
    echo "Resetting existing hugepages..."
    echo 0 > /proc/sys/vm/nr_hugepages 2>/dev/null || true
    sleep 2
    
    # Allocate generous hugepages for SPDK with multi-socket support
    # With $num_nodes NUMA nodes and 4 NVMe devices, allocate 2048 per node (4GB per node)
    # This provides buffer for DPDK initialization across all nodes
    hugepages_per_node=2048
    hugepages_total=$((hugepages_per_node * num_nodes))
    
    echo "Allocating $hugepages_total hugepages total ($hugepages_per_node per node)..."
    echo "This is approximately $((hugepages_total * 2))MB total memory"
    
    # Allocate hugepages globally
    echo $hugepages_total > /proc/sys/vm/nr_hugepages 2>/dev/null || {
        echo "ERROR: Could not allocate $hugepages_total hugepages, trying fallback (1536/node)..."
        # Try smaller allocation if it fails
        hugepages_per_node=1536
        hugepages_total=$((hugepages_per_node * num_nodes))
        echo $hugepages_total > /proc/sys/vm/nr_hugepages 2>/dev/null || {
            echo "ERROR: Could not allocate 1536/node, trying 1024/node..."
            hugepages_per_node=1024
            hugepages_total=$((hugepages_per_node * num_nodes))
            echo $hugepages_total > /proc/sys/vm/nr_hugepages 2>/dev/null || {
                echo "ERROR: Could not allocate hugepages at all"
                return 1
            }
        }
    }
    
    sleep 2
    
    # Verify allocation
    echo ""
    echo "Hugepages allocation verification:"
    actual_hugepages=$(cat /proc/sys/vm/nr_hugepages 2>/dev/null || echo "0")
    echo "Total system hugepages: $actual_hugepages / $hugepages_total"
    
    # Per-node detailed status
    echo ""
    echo "Per-NUMA-node status:"
    for node in $(seq 0 $((num_nodes - 1))); do
        node_path="/sys/devices/system/node/node${node}/hugepages/hugepages-2048kB"
        if [ -d "$node_path" ]; then
            nr=$(cat "$node_path/nr_hugepages" 2>/dev/null || echo "0")
            free=$(cat "$node_path/free_hugepages" 2>/dev/null || echo "0")
            used=$((nr - free))
            echo "  Node $node: allocated=$nr, free=$free, used=$used"
        fi
    done
    
    # Prepare hugetlbfs mount point
    echo ""
    echo "Setting up hugetlbfs filesystem..."
    
    # Create mount directory
    mkdir -p /mnt/huge
    chmod 1777 /mnt/huge
    
    # Unmount if already mounted and remount with proper options
    umount /mnt/huge 2>/dev/null || true
    sleep 1
    
    # Mount hugetlbfs with proper options
    mount -t hugetlbfs -o pagesize=2M,size=$((hugepages_total * 2))M none /mnt/huge 2>/dev/null || {
        echo "ERROR: Could not mount hugetlbfs at /mnt/huge"
        return 1
    }
    
    # Verify mount
    if mount | grep -q "type hugetlbfs"; then
        echo "hugetlbfs mounted successfully at /mnt/huge"
        df -h /mnt/huge 2>/dev/null || true
    else
        echo "ERROR: hugetlbfs mount verification failed"
        return 1
    fi
    
    # Set DPDK/SPDK environment variables for optimal hugepages handling
    export DPDK_MALLOC_HEAP=true
    export HUGETLBFS_PATH=/mnt/huge
    
    # Calculate socket memory for DPDK (use 60% of allocated hugepages to leave buffer)
    # Each hugepage = 2MB, so socket_mem = (hugepages_per_node * 2 * 60 / 100) = hugepages_per_node * 1.2
    socket_mem_per_node=$((hugepages_per_node * 12 / 10))
    
    # Build socket memory string for all NUMA nodes (e.g., "2400,2400,2400,2400,2400,2400,2400,2400")
    SOCKET_MEM=""
    for node in $(seq 0 $((num_nodes - 1))); do
        if [ $node -eq 0 ]; then
            SOCKET_MEM="$socket_mem_per_node"
        else
            SOCKET_MEM="$SOCKET_MEM,$socket_mem_per_node"
        fi
    done
    
    export DPDK_SOCKET_MEM=$SOCKET_MEM
    echo "DPDK socket memory configuration: $DPDK_SOCKET_MEM MB per node"
    
    echo ""
    echo "========================================="
    echo "Hugepages setup complete"
    echo "========================================="
}

while getopts "hsrwlabcdefgjkq:t:" arg
do
    case $arg in
          h)
          usage;;
          s)
          IS_SPDK_SEQWRITE_PRECONDITION=true;;
          r)
          IS_SPDK_RANDWRITE_PRECONDITION=true;;
          w)
          IS_SPDK_ONE_CORE_BAND_TEST=true;;
          l)
          IS_SPDK_ONE_CORE_RANDREAD_LAT_TEST=true;;
          a)
          IS_SPDK_ONE_CORE_RANDWRITE_LAT_TEST=true;;
          b)
          IS_SPDK_ONE_CORE_RANDREAD_TEST=true;;
          c)
          IS_SPDK_ONE_CORE_RANDWRITE_TEST=true;;
          d)
          IS_SPDK_TWO_CORES_RANDREAD_TEST=true;;
          e)
          IS_SPDK_TWO_CORES_RANDWRITE_TEST=true;;
          f)
          IS_SPDK_FOUR_CORES_RANDREAD_TEST=true;;
          g)
          IS_SPDK_FOUR_CORES_RANDWRITE_TEST=true;;
          j)
          IS_SPDK_EIGHT_CORES_RANDREAD_TEST=true;;
          k)
          IS_SPDK_EIGHT_CORES_RANDWRITE_TEST=true;;
          q)
          IODEPTH=${OPTARG};;
          t)
          RUNTIME=${OPTARG};;
    esac
done

#********************************************
# Get CPU->NUMA Node->NVME SSD Topology
#********************************************
get_cpu_numa_nvme_topo()
{
cd $CPWD
rm -f socket_numa_nvme_map
echo "CPU Socket->NUMA Node->NVME SSD BDF Topology:"

# Generate NUMA node to NVME BDF mapping directly
for bdf in $(lspci 2>/dev/null |grep -i "Non-Volatile memory controller" |awk '{print $1}')
do
    numaNode=$(lspci -s $bdf -vvv 2>/dev/null |grep -i "NUMA node" |awk '{print $NF}')
    if [ -z "$numaNode" ]; then
        numaNode=0
    fi
    # Reset per iteration to avoid stale values from previous loop
    nodecores=""
    # Use sysfs cpulist directly - locale-independent and more reliable than lscpu
    if [ -f "/sys/devices/system/node/node${numaNode}/cpulist" ]; then
        nodecores=$(cat "/sys/devices/system/node/node${numaNode}/cpulist" 2>/dev/null)
    fi
    if [ -z "$nodecores" ]; then
        echo "WARNING: Could not read cpulist for NUMA node $numaNode"
        nodecores="0-111"
    fi
    echo "numa_node=$numaNode nvme_bdf=$bdf nodecores=$nodecores" >> socket_numa_nvme_map
done

# If no mapping was created, fallback to simple enumeration
if [ ! -s socket_numa_nvme_map ]; then
    node_idx=0
    for bdf in $(lspci 2>/dev/null |grep -i "Non-Volatile memory controller" |awk '{print $1}'); do
        echo "numa_node=$node_idx nvme_bdf=$bdf nodecores=0-111" >> socket_numa_nvme_map
        node_idx=$((node_idx+1))
    done
fi

echo "Generated topology mapping:"
cat socket_numa_nvme_map 2>/dev/null
}

#*************************************************************
# Allocate N cores from a NUMA node and generate hex mask
# Single Python call per device - safe for any CPU number
# Output: "core1,core2,...,coreN hex_mask"
# Example: "98,99,100,101 0x3c0000000000000000000000000"
#*************************************************************
allocate_and_mask()
{
    local numa_node=$1
    local num_cores=$2
    local offset=$3

    python3 << PYEOF
import sys, os

cpulist_path = f"/sys/devices/system/node/node${numa_node}/cpulist"
if not os.path.exists(cpulist_path):
    print(f"ERROR: {cpulist_path} not found", file=sys.stderr)
    sys.exit(1)

with open(cpulist_path) as f:
    cpulist = f.read().strip()

# Parse cpulist fully: handles "0-13" and "0-3,56-59" etc.
cpus = []
for seg in cpulist.split(','):
    seg = seg.strip()
    if '-' in seg:
        s, e = seg.split('-')
        cpus.extend(range(int(s), int(e) + 1))
    else:
        cpus.append(int(seg))

offset = ${offset}
num_cores = ${num_cores}
available = len(cpus) - offset

if available < num_cores:
    print(f"ERROR: NUMA node ${numa_node} has {len(cpus)} cores total, offset={offset}, "
          f"need {num_cores} but only {available} available", file=sys.stderr)
    sys.exit(1)

selected = cpus[offset:offset + num_cores]

# Generate hex bitmask using Python big int (no overflow for any CPU number)
mask = 0
for c in selected:
    mask |= (1 << c)

# Output: comma-separated cores (no spaces), then space, then hex mask
print(f"{','.join(str(c) for c in selected)} {hex(mask)}")
PYEOF
}

#*************************************************************
# assign 1core of numa node for spdk test (SAFE VERSION)
#*************************************************************
cpubind_1core_rule()
{
cd $CPWD
rm -f nvme_1core_spdk

if [ ! -s socket_numa_nvme_map ]; then
    echo "Error: socket_numa_nvme_map is empty"
    return 1
fi

declare -A node_core_offset
while read line; do
    numa_node=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
    bdf=$(echo "$line" |awk '{print $2}' |awk -F"=" '{print $2}')
    
    offset=${node_core_offset[$numa_node]:-0}
    
    result=$(allocate_and_mask $numa_node 1 $offset) || {
        echo "ERROR: Failed to allocate 1 core for $bdf on NUMA node $numa_node (offset=$offset)"
        return 1
    }
    
    coremask=$(echo "$result" | awk '{print $1}')
    hex_mask=$(echo "$result" | awk '{print $2}')
    node_core_offset[$numa_node]=$((offset + 1))
    
    echo "nvme_bdf=$bdf coremask=$coremask hex_mask=$hex_mask" >> nvme_1core_spdk
done < socket_numa_nvme_map

if [ ! -s nvme_1core_spdk ]; then
    echo "Error: nvme_1core_spdk generation failed"
    return 1
fi

cat nvme_1core_spdk
}

#*************************************************************
# assign 2cores of numa node for spdk test (SAFE VERSION)
#*************************************************************
cpubind_2cores_rule()
{
cd $CPWD
rm -f nvme_2cores_spdk

if [ ! -s socket_numa_nvme_map ]; then
    echo "Error: socket_numa_nvme_map is empty"
    return 1
fi

declare -A node_core_offset
while read line; do
    numa_node=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
    bdf=$(echo "$line" |awk '{print $2}' |awk -F"=" '{print $2}')
    
    offset=${node_core_offset[$numa_node]:-0}
    
    result=$(allocate_and_mask $numa_node 2 $offset) || {
        echo "ERROR: Failed to allocate 2 cores for $bdf on NUMA node $numa_node (offset=$offset)"
        return 1
    }
    
    coremask=$(echo "$result" | awk '{print $1}')
    hex_mask=$(echo "$result" | awk '{print $2}')
    node_core_offset[$numa_node]=$((offset + 2))
    
    echo "nvme_bdf=$bdf coremask=$coremask hex_mask=$hex_mask" >> nvme_2cores_spdk
done < socket_numa_nvme_map

if [ ! -s nvme_2cores_spdk ]; then
    echo "Error: nvme_2cores_spdk generation failed"
    return 1
fi

cat nvme_2cores_spdk
}

#*************************************************************
# assign 4cores of numa node for spdk test (SAFE VERSION)
#*************************************************************
cpubind_4cores_rule()
{
cd $CPWD
rm -f nvme_4cores_spdk

if [ ! -s socket_numa_nvme_map ]; then
    echo "Error: socket_numa_nvme_map is empty"
    return 1
fi

declare -A node_core_offset
while read line; do
    numa_node=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
    bdf=$(echo "$line" |awk '{print $2}' |awk -F"=" '{print $2}')
    
    offset=${node_core_offset[$numa_node]:-0}
    
    result=$(allocate_and_mask $numa_node 4 $offset) || {
        echo "ERROR: Failed to allocate 4 cores for $bdf on NUMA node $numa_node (offset=$offset)"
        return 1
    }
    
    coremask=$(echo "$result" | awk '{print $1}')
    hex_mask=$(echo "$result" | awk '{print $2}')
    node_core_offset[$numa_node]=$((offset + 4))
    
    echo "nvme_bdf=$bdf coremask=$coremask hex_mask=$hex_mask" >> nvme_4cores_spdk
done < socket_numa_nvme_map

if [ ! -s nvme_4cores_spdk ]; then
    echo "Error: nvme_4cores_spdk generation failed"
    return 1
fi

cat nvme_4cores_spdk
}

#*************************************************************
# assign 8cores of numa node for spdk test (SAFE VERSION)
#*************************************************************
cpubind_8cores_rule()
{
cd $CPWD
rm -f nvme_8cores_spdk

if [ ! -s socket_numa_nvme_map ]; then
    echo "Error: socket_numa_nvme_map is empty"
    return 1
fi

declare -A node_core_offset
while read line; do
    numa_node=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
    bdf=$(echo "$line" |awk '{print $2}' |awk -F"=" '{print $2}')
    
    offset=${node_core_offset[$numa_node]:-0}
    
    result=$(allocate_and_mask $numa_node 8 $offset) || {
        echo "ERROR: Failed to allocate 8 cores for $bdf on NUMA node $numa_node (offset=$offset)"
        return 1
    }
    
    coremask=$(echo "$result" | awk '{print $1}')
    hex_mask=$(echo "$result" | awk '{print $2}')
    node_core_offset[$numa_node]=$((offset + 8))
    
    echo "nvme_bdf=$bdf coremask=$coremask hex_mask=$hex_mask" >> nvme_8cores_spdk
done < socket_numa_nvme_map

if [ ! -s nvme_8cores_spdk ]; then
    echo "Error: nvme_8cores_spdk generation failed"
    return 1
fi

cat nvme_8cores_spdk
}

#***********************************************************************************
# start to spdk perf 128k seqwrite bandwidth test with binding 1 core per nvme bdf
#***********************************************************************************
spdk_128k_1core_write_precondition()
{
    rm -f spdk_perf_128k_1core_write_precondition.log
    if [ ! -s nvme_1core_spdk ]; then
        echo "Error: nvme_1core_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 128k sequential write precondition with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w write -t $RUNTIME -c $nvme_coremask -o 131072 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_128k_1core_write_precondition.log &
    done < nvme_1core_spdk
    wait
    sleep 60s
}

spdk_128k_1core_read_bandwidth_test()
{
    rm -f spdk_perf_128k_1core_read_bandwidth.log
    if [ ! -s nvme_1core_spdk ]; then
        echo "Error: nvme_1core_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 128k read bandwidth test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w read -t $RUNTIME -c $nvme_coremask -o 131072 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_128k_1core_read_bandwidth.log &
    done < nvme_1core_spdk
    wait
    sleep 60s
}

spdk_128k_1core_write_bandwidth_test()
{
    rm -f spdk_perf_128k_1core_write_bandwidth.log
    if [ ! -s nvme_1core_spdk ]; then
        echo "Error: nvme_1core_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 128k write bandwidth test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w write -t $RUNTIME -c $nvme_coremask -o 131072 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_128k_1core_write_bandwidth.log &
    done < nvme_1core_spdk
    wait
    sleep 60s
}

spdk_4k_1core_randread_test()
{
    rm -f spdk_perf_4k_1core_randread.log
    if [ ! -s nvme_1core_spdk ]; then
        echo "Error: nvme_1core_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randread test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randread -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_1core_randread.log &
    done < nvme_1core_spdk
    wait
    sleep 60s
}

spdk_4k_1core_randwrite_test()
{
    rm -f spdk_perf_4k_1core_randwrite.log
    if [ ! -s nvme_1core_spdk ]; then
        echo "Error: nvme_1core_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randwrite test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randwrite -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_1core_randwrite.log &
    done < nvme_1core_spdk
    wait
    sleep 60s
}

spdk_4k_1core_randread_lat_test()
{
    rm -f spdk_perf_4k_1core_lat_randread.log
    if [ ! -s nvme_1core_spdk ]; then
        echo "Error: nvme_1core_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randread latency test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randread -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_1core_lat_randread.log &
    done < nvme_1core_spdk
    wait
    sleep 60s
}

spdk_4k_1core_randwrite_lat_test()
{
    rm -f spdk_perf_4k_1core_lat_randwrite.log
    if [ ! -s nvme_1core_spdk ]; then
        echo "Error: nvme_1core_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randwrite latency test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randwrite -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_1core_lat_randwrite.log &
    done < nvme_1core_spdk
    wait
    sleep 60s
}

spdk_4k_2cores_randread_test()
{
    rm -f spdk_perf_4k_2cores_randread.log
    if [ ! -s nvme_2cores_spdk ]; then
        echo "Error: nvme_2cores_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randread test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randread -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_2cores_randread.log &
    done < nvme_2cores_spdk
    wait
    sleep 60s
}

spdk_4k_2cores_randwrite_test()
{
    rm -f spdk_perf_4k_2cores_randwrite.log
    if [ ! -s nvme_2cores_spdk ]; then
        echo "Error: nvme_2cores_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randwrite test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randwrite -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_2cores_randwrite.log &
    done < nvme_2cores_spdk
    wait
    sleep 60s
}

spdk_4k_4cores_randwrite_precondition()
{
    rm -f spdk_perf_4k_4cores_randwrite_precondition.log
    if [ ! -s nvme_4cores_spdk ]; then
        echo "Error: nvme_4cores_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randwrite precondition with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randwrite -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_4cores_randwrite_precondition.log &
    done < nvme_4cores_spdk
    wait
    sleep 60s
}

spdk_4k_4cores_randread_test()
{
    rm -f spdk_perf_4k_4cores_randread.log
    if [ ! -s nvme_4cores_spdk ]; then
        echo "Error: nvme_4cores_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randread test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randread -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_4cores_randread.log &
    done < nvme_4cores_spdk
    wait
    sleep 60s
}

spdk_4k_4cores_randwrite_test()
{
    rm -f spdk_perf_4k_4cores_randwrite.log
    if [ ! -s nvme_4cores_spdk ]; then
        echo "Error: nvme_4cores_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randwrite test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randwrite -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_4cores_randwrite.log &
    done < nvme_4cores_spdk
    wait
    sleep 30s
}

spdk_4k_8cores_randread_test()
{
    rm -f spdk_perf_4k_8cores_randread.log
    if [ ! -s nvme_8cores_spdk ]; then
        echo "Error: nvme_8cores_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randread test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randread -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_8cores_randread.log &
    done < nvme_8cores_spdk
    wait
    sleep 60s
}

spdk_4k_8cores_randwrite_test()
{
    rm -f spdk_perf_4k_8cores_randwrite.log
    if [ ! -s nvme_8cores_spdk ]; then
        echo "Error: nvme_8cores_spdk not found"
        return 1
    fi
    
    while read line; do
        nvme_bdf=$(echo "$line" |awk '{print $1}' |awk -F"=" '{print $2}')
        nvme_coremask=$(echo "$line" |awk '{print $3}' |awk -F"=" '{print $2}')
        echo "start $nvme_bdf spdk perf 4k randwrite test with binding cpu coremask $nvme_coremask"
        $spdk_perf -q $IODEPTH -s 1024 -w randwrite -t $RUNTIME -c $nvme_coremask -o 4096 -r "trtype:PCIe traddr:${nvme_bdf}" 2>&1 |tee -a spdk_perf_4k_8cores_randwrite.log &
    done < nvme_8cores_spdk
    wait
    sleep 30s
}

if [[ $# -eq 0 ]]; then
    usage
    check_tool_installed
    exit 1
fi

# Setup hugepages before running tests
setup_hugepages

if ${IS_SPDK_SEQWRITE_PRECONDITION}; then
    get_cpu_numa_nvme_topo
    cpubind_1core_rule
    spdk_128k_1core_write_precondition
fi

if ${IS_SPDK_RANDWRITE_PRECONDITION}; then
    get_cpu_numa_nvme_topo
    cpubind_4cores_rule
    spdk_4k_4cores_randwrite_precondition
fi

if ${IS_SPDK_ONE_CORE_BAND_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_1core_rule
    spdk_128k_1core_read_bandwidth_test
    spdk_128k_1core_write_bandwidth_test
fi

if ${IS_SPDK_ONE_CORE_RANDREAD_LAT_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_1core_rule
    spdk_4k_1core_randread_lat_test
fi

if ${IS_SPDK_ONE_CORE_RANDWRITE_LAT_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_1core_rule
    spdk_4k_1core_randwrite_lat_test
fi

if ${IS_SPDK_ONE_CORE_RANDREAD_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_1core_rule
    spdk_4k_1core_randread_test
fi

if ${IS_SPDK_ONE_CORE_RANDWRITE_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_1core_rule
    spdk_4k_1core_randwrite_test
fi

if ${IS_SPDK_TWO_CORES_RANDREAD_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_2cores_rule
    spdk_4k_2cores_randread_test
fi

if ${IS_SPDK_TWO_CORES_RANDWRITE_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_2cores_rule
    spdk_4k_2cores_randwrite_test
fi

if ${IS_SPDK_FOUR_CORES_RANDREAD_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_4cores_rule
    spdk_4k_4cores_randread_test
fi

if ${IS_SPDK_FOUR_CORES_RANDWRITE_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_4cores_rule
    spdk_4k_4cores_randwrite_test
fi

if ${IS_SPDK_EIGHT_CORES_RANDREAD_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_8cores_rule
    spdk_4k_8cores_randread_test
fi

if ${IS_SPDK_EIGHT_CORES_RANDWRITE_TEST}; then
    get_cpu_numa_nvme_topo
    cpubind_8cores_rule
    spdk_4k_8cores_randwrite_test
fi
