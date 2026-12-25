#!/bin/bash
set -euo pipefail
LOG_DIR=/root/tools/spdk_setup_20261029_1405
BDF=0000:6d:00.0
SN=100301028269100003
HOST_SN=9800221307646720
NODE=2
GROUP=105
exec > >(tee "$LOG_DIR/target_bind.log") 2>&1
date -Is
[[ $(cat /sys/class/dmi/id/product_serial) == "$HOST_SN" ]]
[[ -x /root/spdk/build/bin/spdk_nvme_perf ]]
[[ $(lsblk -dn -o SERIAL /dev/nvme0n1) == "$SN" ]]
[[ $(cat /sys/bus/pci/devices/$BDF/numa_node) == "$NODE" ]]
[[ $(basename "$(readlink /sys/bus/pci/devices/$BDF/iommu_group)") == "$GROUP" ]]
mapfile -t group_devices < <(find "/sys/kernel/iommu_groups/$GROUP/devices" -mindepth 1 -maxdepth 1 -printf '%f\n')
[[ ${#group_devices[@]} == 1 && ${group_devices[0]} == "$BDF" ]]
[[ $(readlink -f /sys/bus/pci/devices/$BDF/driver) == /sys/bus/pci/drivers/nvme ]]
[[ -z $(lsblk -nr -o MOUNTPOINTS /dev/nvme0n1 | tr -d '[:space:]') ]]
for path in /sys/class/block/nvme0n1/holders /sys/class/block/nvme0n1p*/holders; do
    [[ -d "$path" && -z $(find "$path" -mindepth 1 -maxdepth 1 -print -quit) ]]
done
[[ $(cat /sys/devices/system/node/node$NODE/hugepages/hugepages-2048kB/nr_hugepages) -ge 512 ]]
if ps -eo comm= | grep -Eq '^(fio|spdk_nvme_perf|perf|nvme_hotplug_unified_v2\.sh)$'; then
    echo "A related test process is active; refusing PCI binding."
    exit 2
fi
printf 'HostSN=%s\nTargetSN=%s\nBDF=%s\nSlot=29\nNUMANode=%s\nIOMMUGroup=%s\nOriginalDriver=nvme\n' \
    "$HOST_SN" "$SN" "$BDF" "$NODE" "$GROUP" > "$LOG_DIR/target_bind_identity_before.txt"
modprobe vfio-pci
printf 'vfio-pci\n' > "/sys/bus/pci/devices/$BDF/driver_override"
printf '%s\n' "$BDF" > "/sys/bus/pci/devices/$BDF/driver/unbind"
if ! printf '%s\n' "$BDF" > /sys/bus/pci/drivers_probe; then
    printf '\n' > "/sys/bus/pci/devices/$BDF/driver_override" || true
    printf '%s\n' "$BDF" > /sys/bus/pci/drivers_probe || true
    exit 1
fi
printf '\n' > "/sys/bus/pci/devices/$BDF/driver_override"
if [[ $(readlink -f "/sys/bus/pci/devices/$BDF/driver") != /sys/bus/pci/drivers/vfio-pci ]]; then
    printf 'nvme\n' > "/sys/bus/pci/devices/$BDF/driver_override" || true
    printf '%s\n' "$BDF" > /sys/bus/pci/drivers_probe || true
    printf '\n' > "/sys/bus/pci/devices/$BDF/driver_override" || true
    echo "Target did not bind to vfio-pci; kernel NVMe driver restoration requested."
    exit 1
fi
printf 'TargetDriver=vfio-pci\nHugepagesNode2=1024MB\n' > "$LOG_DIR/target_setup_result.txt"
printf 'nvme-visible:\n'
nvme list | tee "$LOG_DIR/nvme_list_after_binding.txt"
printf 'kernel-nvme-controllers:\n'
find /sys/bus/pci/drivers/nvme -maxdepth 1 -mindepth 1 -type l -printf '%f\n' | sort | tee "$LOG_DIR/kernel_nvme_after_binding.txt"
lspci -k -s "$BDF" | tee "$LOG_DIR/target_driver_after_binding.txt"
test -e "/dev/vfio/$GROUP"
ls -l "/dev/vfio/$GROUP" | tee "$LOG_DIR/vfio_group.txt"
date -Is
