#!/bin/bash
set -eu
cd '/mnt/d/working2/9月/zcode work space/20261013_raid10i_item01_os_iommu'
SSH=(/usr/bin/sshpass -e /usr/bin/ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 root@10.8.149.176)
bash -n collect_os_iommu_ro.sh
timeout 30s "${SSH[@]}" 'cat > /tmp/codex_raid10i_os_iommu_20261013_ro.sh' < collect_os_iommu_ro.sh
timeout 30s "${SSH[@]}" 'bash -n /tmp/codex_raid10i_os_iommu_20261013_ro.sh'
timeout 150s "${SSH[@]}" 'bash /tmp/codex_raid10i_os_iommu_20261013_ro.sh' > 02_os_iommu_raw.txt
