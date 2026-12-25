#!/bin/bash
set -eu
cd '/mnt/d/working2/9月/zcode work space/20261013_raid10i_iommu_enable_01'
SSH=(/usr/bin/sshpass -e /usr/bin/ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 root@10.8.149.176)
bash -n configure_iommu.sh
timeout 30s "${SSH[@]}" 'cat > /tmp/codex_iommu_20261013_configure.sh' < configure_iommu.sh
timeout 30s "${SSH[@]}" 'bash -n /tmp/codex_iommu_20261013_configure.sh'
timeout 90s "${SSH[@]}" 'bash /tmp/codex_iommu_20261013_configure.sh' > 03_configuration.txt
