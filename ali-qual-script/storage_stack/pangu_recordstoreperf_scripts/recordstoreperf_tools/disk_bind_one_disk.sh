#!/usr/bin/env bash
# =============================================================================
# 该脚本用于将NVMe盘的驱动切换到用户态
# 使用方法：./disk_bind_one_disk.sh <driver_name> <bdf>
# =============================================================================

set -e

case "${1:-}" in
    nvme|uio_pci_generic) ;;
    *)
        echo "错误: 仅支持绑定到 nvme 或 uio_pci_generic，当前输入: ${1:-<空>}" >&2
        exit 2
        ;;
esac

if [ -z "${2:-}" ]; then
    echo "使用方法：$0 <nvme|uio_pci_generic> <bdf>" >&2
    exit 2
fi

function linux_iter_pci {
    ## find serial number of device
    lspci -mm -n -D | grep $1 | tr -d '"' | awk -F " " '{print $1}'
}

function linux_bind_driver() {
    bdf="$1"
    driver_name="$2"
    old_driver_name="no driver"
    ven_dev_id=$(lspci -n -s $bdf | cut -d' ' -f3 | sed 's/:/ /')

    if [ -e "/sys/bus/pci/devices/$bdf/driver" ]; then
        old_driver_name=$(basename $(readlink /sys/bus/pci/devices/$bdf/driver))

        if [ "$driver_name" = "$old_driver_name" ]; then
            return 0
        fi

        echo "$ven_dev_id" > "/sys/bus/pci/devices/$bdf/driver/remove_id" 2> /dev/null || true
        echo "$bdf" > "/sys/bus/pci/devices/$bdf/driver/unbind"
    fi

    echo "$bdf ($ven_dev_id): $old_driver_name -> $driver_name"

    echo "$ven_dev_id" > "/sys/bus/pci/drivers/$driver_name/new_id" 2> /dev/null || true
    echo "$bdf" > "/sys/bus/pci/drivers/$driver_name/bind" 2> /dev/null || true
}

function reset_linux_pci {
    driver_name=$1
    bdf=$2

	# load NVMe module
	modprobe $driver_name || true
	linux_bind_driver "$bdf" "$driver_name"

	echo "1" > "/sys/bus/pci/rescan"
}

reset_linux_pci $1 $2

echo "[100%] bind disk to driver:$1 successfully!"
