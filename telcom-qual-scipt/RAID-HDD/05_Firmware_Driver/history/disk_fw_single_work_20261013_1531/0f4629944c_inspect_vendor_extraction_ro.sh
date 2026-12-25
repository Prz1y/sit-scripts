#!/bin/bash
set -u
base=/root/diskfw_vendor_package_20261013_1523
for p in "$base"/bin/*file_list.txt; do printf '\n%s\n' "$p"; head -20 "$p"; done
ls -l "$base/bin"
