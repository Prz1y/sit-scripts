#!/bin/bash
echo "=== OS KERNEL CMDLINE ==="
cat /proc/cmdline

echo ""
echo "=== CPU GOVERNOR ==="
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || echo "not available"

echo ""
echo "=== CPU FREQUENCY INFO ==="
cpupower frequency-info 2>/dev/null | head -10 || echo "cpupower not installed"

echo ""
echo "=== NUMA STATUS ==="
numactl --hardware 2>/dev/null | head -8

echo ""
echo "=== GCC VERSION ==="
gcc --version 2>/dev/null | head -1
