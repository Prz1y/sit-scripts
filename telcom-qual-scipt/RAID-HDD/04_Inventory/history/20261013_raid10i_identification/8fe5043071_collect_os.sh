#!/bin/bash
set -u
date --iso-8601=seconds
printf 'system_serial='; dmidecode -s system-serial-number 2>/dev/null
printf '%s\n' '=== lspci | grep -i sas ==='
lspci | grep -i sas
printf 'pipeline_exit=%s\n' "${PIPESTATUS[*]}"
printf '%s\n' '=== Storage controllers (class and PCI IDs) ==='
lspci -Dnn | grep -Ei 'RAID bus controller|Serial Attached SCSI|SAS'
for bdf in $(lspci -Dn | awk '$2=="0104:" || $2=="0107:" {print $1}'); do
  printf '\n=== lspci -s %s -vvv ===\n' "$bdf"
  lspci -s "$bdf" -vvv
  printf '\n=== PCI IDs and bound driver: %s ===\n' "$bdf"
  for attr in vendor device subsystem_vendor subsystem_device current_link_speed current_link_width max_link_speed max_link_width; do
    printf '%s=' "$attr"; cat "/sys/bus/pci/devices/$bdf/$attr" 2>/dev/null || true
  done
  readlink "/sys/bus/pci/devices/$bdf/driver" || true
done
printf '%s\n' '=== ps3stor driver ==='
modinfo ps3stor 2>/dev/null | grep -E '^(filename|version|description|alias|vermagic):'
printf '%s\n' '=== ps3cli tool path ==='
command -v ps3cli || true
printf '%s\n' '=== BMC LAN address discovery (address field only) ==='
ipmitool lan print 1 2>/dev/null | awk -F: '/^IP Address[[:space:]]*:/ {print $2}'
