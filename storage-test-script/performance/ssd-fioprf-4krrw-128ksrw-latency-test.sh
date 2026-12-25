#!/bin/bash
# Full SSD Performance Test Script (All in One File)
# Set to 8760 for full test (~12h)
TEST_TIME=10  
# Update with *YOUR* disk names 
# 12disk example (sdb sdc sdd sde sdf sdg sdh sdi sdj sdk sdl sdm)
DISKS=(sdb sdc sdd sde sdf sdg)  
RESULT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_FILE="$RESULT_DIR/ssd_test_results_$(date +"%Y%m%d_%H%M%S").txt"

echo "Starting full SSD performance test on disks: ${DISKS[*]}"
echo "Test duration per mode: $TEST_TIME seconds"
echo "All results will be saved in: $OUTPUT_FILE"

> "$OUTPUT_FILE"

# 4K Random Read IOPS 
test_4k_rr() {
    echo "=== 4K Random Read IOPS Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=4k_rr_"$disk" --filename=/dev/"$disk" --rw=randread --bs=4k --iodepth=1 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 4K Random Write IOPS 
test_4k_rw() {
    echo "=== 4K Random Write IOPS Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=4k_rw_"$disk" --filename=/dev/"$disk" --rw=randwrite --bs=4k --iodepth=1 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 128K Sequential Read Bandwidth 
test_128k_sr() {
    echo "=== 128K Sequential Read Bandwidth Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=128k_sr_"$disk" --filename=/dev/"$disk" --rw=read --bs=128k --iodepth=1 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 128K Sequential Write Bandwidth 
test_128k_sw() {
    echo "=== 128K Sequential Write Bandwidth Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=128k_sw_"$disk" --filename=/dev/"$disk" --rw=write --bs=128k --iodepth=1 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 1024K Sequential Read Bandwidth 
test_1024k_sr() {
    echo "=== 1024K Sequential Read Bandwidth Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=1024k_sr_"$disk" --filename=/dev/"$disk" --rw=read --bs=1024k --iodepth=32 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 1024K Sequential Write Bandwidth 
test_1024k_sw() {
    echo "=== 1024K Sequential Write Bandwidth Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=1024k_sw_"$disk" --filename=/dev/"$disk" --rw=write --bs=1024k --iodepth=32 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# Run all tests
test_4k_rr
test_4k_rw
test_128k_sr
test_128k_sw
test_1024k_sr
test_1024k_sw

echo "All tests completed. Results saved in $OUTPUT_FILE"