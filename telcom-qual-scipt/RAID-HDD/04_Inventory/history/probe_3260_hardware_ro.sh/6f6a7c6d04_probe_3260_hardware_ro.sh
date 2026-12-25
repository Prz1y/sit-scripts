#!/bin/bash
set -u
printf '%s\n' '=== PLATFORM ==='
hostname -f 2>/dev/null || hostname
uname -a
printf 'serial='; dmidecode -s system-serial-number 2>/dev/null || true
printf 'cmdline='; cat /proc/cmdline
printf '%s\n' '=== RAID/SAS PCI ==='
lspci -Dnnk | grep -A4 -iE 'raid|sas|storage controller' || true
printf '%s\n' '=== DRIVER/PACKAGE/TOOLS ==='
lsmod | grep -iE 'ps3stor|megaraid|mpt3sas|sas' || true
modinfo ps3stor 2>/dev/null | grep -E '^(filename|version|vermagic):' || true
rpm -q ps3stor 2>/dev/null || true
for c in ps3cli fio lsscsi smartctl storcli64; do command -v "$c" 2>/dev/null || true; done
fio --version 2>/dev/null || true
printf '%s\n' '=== BLOCK DEVICES ==='
lsblk -p -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINTS,MODEL,SERIAL,RO 2>&1
printf '%s\n' '=== SCSI DEVICES ==='
lsscsi -g 2>&1 || true
printf '%s\n' '=== MOUNTS ==='
findmnt -rn -o SOURCE,TARGET,FSTYPE,OPTIONS 2>&1 | head -80
printf '%s\n' '=== END_HARDWARE_PROBE ==='