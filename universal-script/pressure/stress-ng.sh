#!/bin/bash

# ========== Configuration ==========
DURATION=30000              # Total test duration in seconds
VM_PERCENT=90               # Memory usage percentage
LOG_FILE="stress-ng_$(date +%Y%m%d_%H%M%S).log"

# ========== Dependency Check ==========
if ! command -v stress-ng &> /dev/null; then
    echo "Error: stress-ng is not installed. Please install it first (e.g., sudo apt install stress-ng or sudo dnf install stress-ng)" >&2
    exit 1
fi

# ========== Calculate Memory Size Once ==========
# Get total physical memory in bytes from the MemTotal line
TOTAL_MEM_KB=$(grep '^MemTotal:' /proc/meminfo | awk '{print $2}')
if [ -z "$TOTAL_MEM_KB" ] || [ "$TOTAL_MEM_KB" -le 0 ]; then
    echo "Error: Could not retrieve system memory information from /proc/meminfo" >&2
    exit 1
fi
# Convert KB to Bytes and calculate target VM size
TOTAL_MEM_BYTES=$((TOTAL_MEM_KB * 1024))
VM_BYTES=$(( (TOTAL_MEM_BYTES * VM_PERCENT) / 100 ))

echo "Log file: $LOG_FILE"
echo "----------------------------------------"

{
    echo "[$(date)] Starting stress-ng stress test"
    echo "[$(date)] Total Duration: ${DURATION} seconds"
    echo "[$(date)] CPU Cores Used: $(nproc)"
    echo "[$(date)] Memory Stress: ${VM_PERCENT}% (~${VM_BYTES} bytes)"

    start_time=$(date +%s)
    end_time=$((start_time + DURATION))

    round=1
    while [ $(date +%s) -lt $end_time ]; do
        remaining=$((end_time - $(date +%s)))
        if [ $remaining -le 0 ]; then
            break
        fi

        # Determine the duration for this round, capped at 600s or the remaining time
        round_time=$(( remaining < 600 ? remaining : 600 ))

        echo "[$(date)] Round ${round} starting (Duration: ${round_time} seconds)..."

        # Run stress-ng for the calculated round time
        stress-ng \
            --cpu $(nproc) \
            --vm 1 \
            --vm-bytes ${VM_BYTES} \
            --vm-keep \
            --timeout ${round_time}s \
            --metrics-brief

        # Check the exit status of stress-ng
        if [ $? -ne 0 ]; then
            echo "[$(date)] Warning: stress-ng exited abnormally during round ${round}" >&2
            # Optional: Decide whether to continue or exit based on policy
            # exit 1
        fi

        echo "[$(date)] Round ${round} completed"
        ((round++))
    done

    echo "[$(date)] ALL DONE!"
} 2>&1 | tee "$LOG_FILE"

echo "----------------------------------------"
echo "Log saved to: $LOG_FILE"