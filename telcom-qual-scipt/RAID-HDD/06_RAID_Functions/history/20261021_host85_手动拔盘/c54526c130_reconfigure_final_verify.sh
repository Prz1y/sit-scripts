#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021
exec > >(tee "$base/reconfigure_final_verify_20261021.txt") 2>&1
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
printf '\n=== ALL CONTROLLERS ===\n'
ps3cli /call show all
printf '\n=== 10I TARGET VD AND PD ===\n'
ps3cli /c1 show all
printf '\n=== 18I NO VD ===\n'
ps3cli /c3 show all
printf '\n=== DEVICE MAPPING ===\n'
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
printf '\n=== ACTIVE IO CHECK ===\n'
pgrep -a -x fio || true
pgrep -a -x dd || true
date -Is
