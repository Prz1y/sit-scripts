#!/bin/bash
set -Eeuo pipefail
lsblk -dn -o NAME,SIZE,WWN /dev/sdb
udevadm info --query=property --name=/dev/sdb | grep -E '^(ID_WWN|ID_PATH|ID_SERIAL|ID_SCSI_SERIAL)='
readlink -f /sys/class/block/sdb/device
