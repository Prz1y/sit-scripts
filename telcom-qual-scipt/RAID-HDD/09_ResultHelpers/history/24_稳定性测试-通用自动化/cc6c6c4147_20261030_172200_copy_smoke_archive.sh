#!/bin/bash
set -euo pipefail
task=/root/ctyun_reboot_10i_85_20261030_170745
src=/root/ctyun_reboot_script_v1.8/x86_64/202511261-cycle-logs-1793352699.tar.gz
dst=$task/smoke_archive
mkdir -p "$dst"
cp -- "$src" "$dst/202511261-cycle-logs-1793352699.tar.gz"
sha256sum "$src" "$dst/202511261-cycle-logs-1793352699.tar.gz"