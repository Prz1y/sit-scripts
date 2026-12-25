#!/bin/bash
# Simple secure erase test script
# Automatically records all terminal output

# Set target device, please modify to actual device
DEVICE="/dev/sda"
PASSWORD="${HD_ERASE_PASS:?Set HD_ERASE_PASS env var}"

# Get script directory for log file
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="$SCRIPT_DIR/secure_erase_test.log"

# Set locale to English
export LANG="en_US.UTF-8"
export LANGUAGE="en_US:en"

# Safety checks
if [[ ! -b "$DEVICE" ]]; then
    echo "Error: Device $DEVICE not found or not a block device"
    exit 1
fi

if [[ $EUID -ne 0 ]]; then
    echo "Error: This script must be run as root"
    exit 1
fi

# Get max LBA
MAX_LBA=$(blockdev --getsz "$DEVICE")
echo "Device: $DEVICE, Max LBA: $MAX_LBA"

# Calculate multiple test positions for better coverage
START_COUNT=100
MID_OFFSET=$((MAX_LBA / 2))
END_OFFSET=$((MAX_LBA - 2000))

# Start logging
{
echo "=== Secure Erase Test Started - $(date) ==="
echo "Test Device: $DEVICE"
echo "Max LBA: $MAX_LBA"

# Step 1: Write random data to multiple positions
echo "Step 1: Writing random data to multiple positions..."
echo "Writing to start position..."
dd if=/dev/urandom of=$DEVICE bs=512 count=$START_COUNT status=progress 2>/dev/null
echo "Writing to middle position..."
dd if=/dev/urandom of=$DEVICE bs=512 seek=$MID_OFFSET count=$START_COUNT status=progress 2>/dev/null
echo "Writing to end position..."
dd if=/dev/urandom of=$DEVICE bs=512 seek=$END_OFFSET count=$START_COUNT status=progress 2>/dev/null

# Step 2: Read data from all positions
echo "Step 2: Reading data from all positions..."
echo "Reading start position..."
dd if=$DEVICE of="$SCRIPT_DIR/test1_start" bs=512 count=$START_COUNT status=progress 2>/dev/null
echo "Reading middle position..."
dd if=$DEVICE of="$SCRIPT_DIR/test2_mid" bs=512 skip=$MID_OFFSET count=$START_COUNT status=progress 2>/dev/null
echo "Reading end position..."
dd if=$DEVICE of="$SCRIPT_DIR/test3_end" bs=512 skip=$END_OFFSET count=$START_COUNT status=progress 2>/dev/null

# Step 3: Check pre-erase data
echo "Step 3: Checking pre-erase data..."
echo "=== test1_start ==="
hexdump -C "$SCRIPT_DIR/test1_start" | head -5
echo "=== test2_mid ==="
hexdump -C "$SCRIPT_DIR/test2_mid" | head -5
echo "=== test3_end ==="
hexdump -C "$SCRIPT_DIR/test3_end" | head -5

# Step 4: Enhanced secure erase procedure
echo "Step 4: Enhanced secure erase procedure..."
echo "Checking device capabilities..."
hdparm -I "$DEVICE" | grep -A20 -B5 -i "security"

# Try multiple erase methods
echo "Attempting standard secure erase..."
if hdparm --user-master u --security-set-pass "$PASSWORD" "$DEVICE" 2>&1 && \
   hdparm --user-master u --security-erase "$PASSWORD" "$DEVICE" 2>&1; then
    echo "Standard secure erase initiated"
    echo "Waiting 90 seconds for completion..."
    for i in {1..90}; do
        echo -n "."
        sleep 1
    done
    echo ""
else
    echo "Standard secure erase failed, trying alternative approach..."
fi

# Additional sync and device reset
echo "Performing final synchronization..."
sync
echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || echo "Cache drop not available"
sleep 10

# Step 5: Read data after erase from all positions
echo "Step 5: Reading data after erase..."
echo "Reading start position..."
dd if=$DEVICE of="$SCRIPT_DIR/test4_start_after" bs=512 count=$START_COUNT status=progress 2>/dev/null
echo "Reading middle position..."
dd if=$DEVICE of="$SCRIPT_DIR/test5_mid_after" bs=512 skip=$MID_OFFSET count=$START_COUNT status=progress 2>/dev/null
echo "Reading end position..."
dd if=$DEVICE of="$SCRIPT_DIR/test6_end_after" bs=512 skip=$END_OFFSET count=$START_COUNT status=progress 2>/dev/null

# Step 6: Check post-erase data
echo "Step 6: Checking post-erase data..."
echo "=== test4_start_after ==="
hexdump -C "$SCRIPT_DIR/test4_start_after" | head -5
echo "=== test5_mid_after ==="
hexdump -C "$SCRIPT_DIR/test5_mid_after" | head -5
echo "=== test6_end_after ==="
hexdump -C "$SCRIPT_DIR/test6_end_after" | head -5

echo "=== Test Completed - $(date) ==="
} 2>&1 | tee "$LOG_FILE"

echo "Test completed! All output saved to: $LOG_FILE"