#!/bin/bash
# Full SSD Performance Test Script with NUMA binding
# Set to 8760 for full test (~12h)
TEST_TIME=300  
# Update with *YOUR* disk names and NUMA nodes
# Format: disk:numa_node
DISK_NUMA_MAP=(
    "nvme0n1:0"
    "nvme1n1:1"
    "nvme2n1:2"
    "nvme3n1:3"
)
RESULT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_FILE="$RESULT_DIR/ssd_test_results_$(date +"%Y%m%d_%H%M%S").txt"

echo "Starting full SSD performance test"
echo "Test duration per mode: $TEST_TIME seconds"
echo "All results will be saved in: $OUTPUT_FILE"

> "$OUTPUT_FILE"

# 4K Random Read IOPS 
test_4k_rr() {
    echo "=== 4K Random Read IOPS Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk_numa in "${DISK_NUMA_MAP[@]}"; do
        IFS=':' read -r disk numa <<< "$disk_numa"
        numactl --cpunodebind=$numa --membind=$numa fio --name=4k_rr_"$disk" --filename=/dev/"$disk" --rw=randread --bs=4k --iodepth=512 --direct=1 --numjobs=16 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 4K Random Write IOPS 
test_4k_rw() {
    echo "=== 4K Random Write IOPS Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk_numa in "${DISK_NUMA_MAP[@]}"; do
        IFS=':' read -r disk numa <<< "$disk_numa"
        numactl --cpunodebind=$numa --membind=$numa fio --name=4k_rw_"$disk" --filename=/dev/"$disk" --rw=randwrite --bs=4k --iodepth=8 --direct=1 --numjobs=8 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 128K Sequential Read Bandwidth 
test_128k_sr() {
    echo "=== 128K Sequential Read Bandwidth Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk_numa in "${DISK_NUMA_MAP[@]}"; do
        IFS=':' read -r disk numa <<< "$disk_numa"
        numactl --cpunodebind=$numa --membind=$numa fio --name=128k_sr_"$disk" --filename=/dev/"$disk" --rw=read --bs=128k --iodepth=512 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 128K Sequential Write Bandwidth 
test_128k_sw() {
    echo "=== 128K Sequential Write Bandwidth Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk_numa in "${DISK_NUMA_MAP[@]}"; do
        IFS=':' read -r disk numa <<< "$disk_numa"
        numactl --cpunodebind=$numa --membind=$numa fio --name=128k_sw_"$disk" --filename=/dev/"$disk" --rw=write --bs=128k --iodepth=128 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 4K Q1T1 Read Latency
test_4k_q1t1_r() {
    echo "=== 4K Q1T1 Read Latency Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk_numa in "${DISK_NUMA_MAP[@]}"; do
        IFS=':' read -r disk numa <<< "$disk_numa"
        numactl --cpunodebind=$numa --membind=$numa fio --name=4k_q1t1_r_"$disk" --filename=/dev/"$disk" --rw=randread --bs=4k --iodepth=1 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 4K Q1T1 Write Latency
test_4k_q1t1_w() {
    echo "=== 4K Q1T1 Write Latency Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk_numa in "${DISK_NUMA_MAP[@]}"; do
        IFS=':' read -r disk numa <<< "$disk_numa"
        numactl --cpunodebind=$numa --membind=$numa fio --name=4k_q1t1_w_"$disk" --filename=/dev/"$disk" --rw=randwrite --bs=4k --iodepth=1 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# Run all tests
test_4k_rr
#test_4k_rw
#test_128k_sr
#test_128k_sw
#test_4k_q1t1_r
#test_4k_q1t1_w