#!/bin/bash
# Disk performance test script (6 modes, concurrent execution, single output file)
TEST_TIME=60
DISKS=(sdn)
RESULT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_FILE="$RESULT_DIR/disk_test_results.txt"
echo "Starting disk performance test (6 modes), test time: $TEST_TIME seconds per disk"
echo "Results will be saved in: $OUTPUT_FILE"

# Warm-up function - runs before all tests
warmup_disks() {
    echo "=== Disk Warm-up ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        echo "Warming up /dev/$disk..." >> "$OUTPUT_FILE"
        fio --name=warmup_"$disk" --filename=/dev/"$disk" --rw=randwrite --bs=4K --iodepth=32 --direct=1 --numjobs=1 --ioengine=libaio --runtime=30 --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "Warm-up completed for all disks." >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
}

# Sequential Read (concurrent)
test_seq_read() {
    echo "=== Sequential Read Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=seq_read_"$disk" --filename=/dev/"$disk" --rw=read --bs=128K --iodepth=64 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"

}

# Sequential Write (concurrent)
test_seq_write() {
    echo "=== Sequential Write Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=seq_write_"$disk" --filename=/dev/"$disk" --rw=write --bs=128K --iodepth=64 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 4K Random Read QD32 (concurrent)
test_rand_read_4k() {
    echo "=== 4K Random Read QD32 Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=rand_read_4k_"$disk" --filename=/dev/"$disk" --rw=randread --bs=4K --iodepth=32 --direct=1 --numjobs=8 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 4K Random Write QD32 (concurrent)
test_rand_write_4k() {
    echo "=== 4K Random Write QD32 Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=rand_write_4k_"$disk" --filename=/dev/"$disk" --rw=randwrite --bs=4K --iodepth=32 --direct=1 --numjobs=4 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 4K Random Read Q1N1 (concurrent)
test_rand_read_4k_q1n1() {
    echo "=== 4K Random Read Q1N1 Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=rand_read_4k_q1n1_"$disk" --filename=/dev/"$disk" --rw=randread --bs=4K --iodepth=1 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

# 4K Random Write Q1N1 (concurrent)
test_rand_write_4k_q1n1() {
    echo "=== 4K Random Write Q1N1 Test ===" >> "$OUTPUT_FILE"
    local pids=()
    for disk in "${DISKS[@]}"; do
        fio --name=rand_write_4k_q1n1_"$disk" --filename=/dev/"$disk" --rw=randwrite --bs=4K --iodepth=1 --direct=1 --numjobs=1 --ioengine=libaio --runtime=$TEST_TIME --time_based --group_reporting >> "$OUTPUT_FILE" 2>&1 &
        pids+=($!)
    done
    wait "${pids[@]}"
    echo "" >> "$OUTPUT_FILE"
}

> "$OUTPUT_FILE"

# Run warm-up before all tests
warmup_disks

test_seq_read
test_seq_write
test_rand_read_4k
test_rand_write_4k
test_rand_read_4k_q1n1
test_rand_write_4k_q1n1

echo "All tests completed, results saved in $OUTPUT_FILE"

