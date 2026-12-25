#!/bin/bash

# 加载密码卡主驱动并设置队列、超时等运行参数。
sudo insmod /lib/modules/$(uname -r)/kernel/drivers/qcsm/qcsm.ko pf_queue=4 timeout_sec=20 disable_hwrng=1 disable_iommu_check=1

sleep 4

# 加载 ioctl 接口模块，供用户态测试程序访问密码卡。
sudo insmod /lib/modules/$(uname -r)/kernel/drivers/qcsm/qcsm_ioctl.ko key_scope=0 dev_mode=0777
