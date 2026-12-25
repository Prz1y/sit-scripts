#!/bin/bash
set -euo pipefail
cd /root/ctyun_reboot_script_v1.8/x86_64
sha256sum ctyun_cycle_launch.sh ctyun_system_check.sh ctyun_system_info.sh
stat -c '%a %n' ctyun_cycle_launch.sh ctyun_system_check.sh ctyun_system_info.sh