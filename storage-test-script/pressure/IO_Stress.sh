#!/bin/bash
# IO stress test script for specific disks
# Date: 2021/10/22

# Check parameters
if [ $# -eq 0 ]; then
    echo "Usage: $0 <disk1> [disk2] [disk3] ..."
    echo "Example: $0 sda sdb sdc"
    exit 1
fi

# Test configuration
TOTAL_ITERATIONS=288
SLEEP_INTERVAL=60

# Get specified disk devices
DISKS=("$@")
LOG_FILES=()
TEST_SIZES=("1024" "500" "3072")  # MB

# Create log files for each disk
for disk in "${DISKS[@]}"; do
    LOG_FILES+=("IO_stress_${disk}.txt")
done

# Create separator line
create_separator() {
    printf '%*s\n' 93 | tr ' ' '-'
}

# Run single test
run_test() {
    local disk=$1
    local size=$2
    local log_file=$3
    local iteration=$4
    
    # Create separator
    create_separator | tee -a "$log_file"
    
    # IO write stress test - directly write to disk
    echo "============This is $iteration times IO write stress on /dev/$disk=============" | tee -a "$log_file"
    dd if=/dev/zero of=/dev/$disk bs=1M count=$size oflag=direct status=none 2>&1 | tee -a "$log_file"
    sleep $SLEEP_INTERVAL
    
    # IO read stress test
    echo "============This is $iteration times IO read stress on /dev/$disk=============" | tee -a "$log_file"
    dd if=/dev/$disk of=/dev/null bs=1M count=$size iflag=direct status=none 2>&1 | tee -a "$log_file"
    sleep $SLEEP_INTERVAL
}

# Check if disks exist
check_disks() {
    for disk in "${DISKS[@]}"; do
        if [ ! -b "/dev/$disk" ]; then
            echo "Error: /dev/$disk does not exist or is not a block device"
            exit 1
        fi
    done
}

# Main test loop
main() {
    # Check disks
    check_disks
    
    echo "Starting IO stress test on disks: ${DISKS[*]}"
    
    for i in $(seq 1 $TOTAL_ITERATIONS); do
        for j in "${!DISKS[@]}"; do
            run_test "${DISKS[$j]}" "${TEST_SIZES[0]}" "${LOG_FILES[$j]}" "$i"
        done
    done
    
    echo "IO stress test completed after $TOTAL_ITERATIONS iterations on disks: ${DISKS[*]}"
}

# Execute main function
main