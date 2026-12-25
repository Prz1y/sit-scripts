#!/bin/bash
set -u
printf 'serial='; dmidecode -s system-serial-number 2>/dev/null || true
printf '%s\n' '=== CPU_PLATFORM ==='
lscpu | grep -E '^(Architecture|Vendor ID|Model name|CPU family|Model):'
printf '%s\n' '=== IOMMU_RUNTIME ==='
printf 'iommu_groups='; find /sys/kernel/iommu_groups -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l
find /sys/kernel/iommu_groups -mindepth 1 -maxdepth 1 -type d -printf '%f ' 2>/dev/null; printf '\n'
printf '%s\n' '=== IOMMU_MODULES ==='
lsmod | grep -iE 'iommu|amd' || true
printf '%s\n' '=== COMMAND_LINE ==='
cat /proc/cmdline