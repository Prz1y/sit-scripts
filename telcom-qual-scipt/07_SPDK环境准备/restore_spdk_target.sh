#!/bin/bash
set -euo pipefail
LOG_DIR=/root/tools/spdk_setup_20261029_1405
BDF=0000:6d:00.0
HOST_SN=9800221307646720
exec > >(tee "$LOG_DIR/target_restore.log") 2>&1
date -Is
[[ $(cat /sys/class/dmi/id/product_serial) == "$HOST_SN" ]]
[[ -e "/sys/bus/pci/devices/$BDF" ]]
current=$(basename "$(readlink -f "/sys/bus/pci/devices/$BDF/driver")")
[[ "$current" == vfio-pci || "$current" == nvme ]]
if [[ "$current" == vfio-pci ]]; then
    printf '%s\n' "$BDF" > "/sys/bus/pci/drivers/vfio-pci/unbind"
fi
printf 'nvme\n' > "/sys/bus/pci/devices/$BDF/driver_override"
printf '%s\n' "$BDF" > /sys/bus/pci/drivers_probe
printf '\n' > "/sys/bus/pci/devices/$BDF/driver_override"
[[ $(basename "$(readlink -f "/sys/bus/pci/devices/$BDF/driver")") == nvme ]]
nvme list | tee "$LOG_DIR/nvme_list_after_restore.txt"
lspci -k -s "$BDF" | tee "$LOG_DIR/target_driver_after_restore.txt"
date -Is
