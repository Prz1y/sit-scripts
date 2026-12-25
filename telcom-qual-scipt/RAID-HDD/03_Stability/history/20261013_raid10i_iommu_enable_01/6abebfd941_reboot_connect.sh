#!/bin/bash
set -u
cd '/mnt/d/working2/9月/zcode work space/20261013_raid10i_iommu_enable_01'
timeout 25s /usr/bin/sshpass -e /usr/bin/ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 root@10.8.149.176 'systemctl reboot' > 04_reboot_request.txt 2>&1
rc=$?
printf 'REBOOT_REQUEST_SSH_EXIT=%s\n' "$rc" >> 04_reboot_request.txt
exit 0
