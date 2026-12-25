#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_20261020/single_host
data=/home/raid10i_supercap_20261020/cardA/single_host
exec > >(tee "$base/input.txt") 2>&1
set -x
date -Is
dd if=/dev/urandom of="$data/in_1" bs=1M count=16384 iflag=fullblock conv=excl,fsync status=progress
stat -c '%n %s bytes' "$data/in_1"
md5sum "$data/in_1" | tee "$base/input.md5"
date -Is
