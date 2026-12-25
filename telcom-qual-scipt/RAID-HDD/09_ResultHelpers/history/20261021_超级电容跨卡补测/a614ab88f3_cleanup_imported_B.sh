#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021
set -x
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
grep -F CARD_B_CONTROL_MD5_DIFFERENT_PASS "$base/verification/card_B.txt"
[[ $(cat "$base/card_A_verified.md5") == 8b4ca4e856e34d537cc31b600392bc3e ]]
ps3cli /c1 /e0 /s2 show all | grep -F 69HV71RF
ps3cli /c1 /v2 show all | tee "$base/cleanup_B_target.txt"
grep -F SC13_POWERLOSS "$base/cleanup_B_target.txt"
grep -F 22a5000155f71d1a "$base/cleanup_B_target.txt"
device=$(sed -n 's/.*OS Drive Name[[:space:]]*=[[:space:]]*//p' "$base/cleanup_B_target.txt")
[[ -b "$device" ]]
[[ -z $(lsblk -nr -o MOUNTPOINTS "$device" | tr -d '[:space:]') ]]
if fuser "$device" 2>/dev/null; then echo STOP_IMPORTED_VD_IN_USE; exit 44; fi
ps3cli /c1 /v2 del
ps3cli /c1 /vall show
ps3cli /c1 /e0 /s2 show
ps3cli /c1 /e0 /s2 start locate
date -Is
echo CARD_B_IMPORTED_TEST_VD_REMOVED
