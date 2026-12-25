#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021/input
data=/home/raid10i_supercap_cross_20261021/cardA
mkdir -p "$base" "$data"
exec > >(tee "$base/prepare.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
[[ ! -e "$data/in_1" ]]
dd if=/dev/urandom of="$data/in_1" bs=1M count=16384 iflag=fullblock conv=excl,fsync status=progress
[[ $(stat -c %s "$data/in_1") == 17179869184 ]]
md5sum "$data/in_1" | tee "$base/input.md5"
date -Is
echo FRESH_INPUT_READY
