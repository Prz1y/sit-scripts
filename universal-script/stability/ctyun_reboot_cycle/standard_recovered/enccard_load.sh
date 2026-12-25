#!/bin/bash

sudo insmod /lib/modules/$(uname -r)/kernel/drivers/qcsm/qcsm.ko pf_queue=4 timeout_sec=20 disable_hwrng=1 disable_iommu_check=1

sleep 4

sudo insmod /lib/modules/$(uname -r)/kernel/drivers/qcsm/qcsm_ioctl.ko key_scope=0 dev_mode=0777
