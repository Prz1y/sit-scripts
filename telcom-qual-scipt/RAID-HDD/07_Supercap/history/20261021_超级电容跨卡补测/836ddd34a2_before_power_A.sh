#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021
mkdir -p "$base/power"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
exec > >(tee "$base/power/before_power.txt") 2>&1
set -x
date -Is
cat /proc/sys/kernel/random/boot_id | tee "$base/power/boot_id_before.txt"
uptime -s
pgrep -ax fio || true
pgrep -ax dd || true
cat "$base/input/input.md5"
cat "$base/write/dd_exit.txt"
ps3cli /c1 show preservedcache
ps3cli /c1 /bbu show all > "$base/power/bbu_before.txt"
ipmitool sel elist > "$base/power/sel_before.txt"
ipmitool chassis power status
date -Is | tee "$base/power/manual_power_ready_at.txt"
