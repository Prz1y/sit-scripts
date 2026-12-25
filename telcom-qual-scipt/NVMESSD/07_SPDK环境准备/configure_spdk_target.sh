#!/bin/bash
set -euo pipefail
LOG_DIR=/root/tools/spdk_setup_20261029_1405
BDF=0000:6d:00.0
SN=100301028269100003
HOST_SN=9800221307646720
NODE=2
HUGEMEM_MB=1024
mkdir -p "$LOG_DIR"
exec > >(tee "$LOG_DIR/target_setup.log") 2>&1
date -Is
[[ $(cat /sys/class/dmi/id/product_serial) == "$HOST_SN" ]]
[[ $(cat /sys/module/pciehp/parameters/pciehp_poll_mode) == N ]]
[[ $(lsblk -dn -o SERIAL /dev/nvme0n1) == "$SN" ]]
[[ $(readlink -f "/sys/bus/pci/devices/$BDF/driver") == /sys/bus/pci/drivers/nvme ]]
[[ $(cat "/sys/bus/pci/devices/$BDF/numa_node") == "$NODE" ]]
group=$(basename "$(readlink "/sys/bus/pci/devices/$BDF/iommu_group")")
mapfile -t group_devices < <(find "/sys/kernel/iommu_groups/$group/devices" -mindepth 1 -maxdepth 1 -printf '%f\n')
[[ ${#group_devices[@]} == 1 && ${group_devices[0]} == "$BDF" ]]
[[ -z $(lsblk -nr -o MOUNTPOINTS /dev/nvme0n1 | tr -d '[:space:]') ]]
for path in /sys/class/block/nvme0n1/holders /sys/class/block/nvme0n1p*/holders; do
    [[ -d "$path" && -z $(find "$path" -mindepth 1 -maxdepth 1 -print -quit) ]]
done
if ps -eo comm= | grep -Eq '^(fio|spdk_nvme_perf|perf|nvme_hotplug_unified_v2\.sh)$'; then
    echo "A related test process is active; refusing PCI binding."
    exit 2
fi
printf 'HostSN=%s\nTargetSN=%s\nBDF=%s\nSlot=29\nNUMANode=%s\nIOMMUGroup=%s\nOriginalDriver=nvme\n' \
    "$HOST_SN" "$SN" "$BDF" "$NODE" "$group" > "$LOG_DIR/target_identity_before.txt"
printf 'CaseCommand=/root/spdk/build/bin/spdk_nvme_perf -q 128 -s 1024 -w randrw -M 70 -t 600 -o 4096 -r trtype:PCIe,traddr:%s\n' "$BDF" > "$LOG_DIR/case_command.txt"
export PCI_ALLOWED="$BDF" DEV_TYPE=NVME HUGEMEM="$HUGEMEM_MB" HUGENODE="$NODE" TARGET_USER=root
/root/spdk/scripts/setup.sh config
driver=$(basename "$(readlink -f "/sys/bus/pci/devices/$BDF/driver")")
[[ "$driver" == vfio-pci ]]
printf 'TargetDriver=%s\n' "$driver" > "$LOG_DIR/target_setup_result.txt"
printf 'HugepagesTotal=%s\nHugepagesFree=%s\n' \
    "$(cat "/sys/devices/system/node/node$NODE/hugepages/hugepages-2048kB/nr_hugepages")" \
    "$(cat "/sys/devices/system/node/node$NODE/hugepages/hugepages-2048kB/free_hugepages")" >> "$LOG_DIR/target_setup_result.txt"
printf 'nvme-visible:\n'
nvme list | tee "$LOG_DIR/nvme_list_after_binding.txt"
printf 'other-kernel-nvme-controllers:\n'
find /sys/bus/pci/drivers/nvme -maxdepth 1 -mindepth 1 -type l -printf '%f\n' | sort | tee "$LOG_DIR/kernel_nvme_after_binding.txt"
lspci -k -s "$BDF" | tee "$LOG_DIR/target_driver_after_binding.txt"
date -Is
