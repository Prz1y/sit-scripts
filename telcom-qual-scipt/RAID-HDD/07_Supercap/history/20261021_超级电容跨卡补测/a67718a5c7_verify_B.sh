#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_cross_20261021
data=/home/raid10i_supercap_cross_20261021/cardB
mkdir -p "$base/verification"
exec > >(tee "$base/verification/card_B.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
[[ $(cat "$base/read_B/process_exit.txt") == 0 ]]
grep -F 'SCP_EXIT_CODE=0' "$base/scp_input_A_to_B.txt"
[[ $(stat -c %s "$data/in_2") == 17179869184 ]]
[[ $(stat -c %s "$data/out_2") == 17179869184 ]]
cat "$base/in_2.md5" "$base/read_B/out_2.md5" | tee "$base/verification/card_B_md5.txt"
input_md5=$(awk '{print $1}' "$base/in_2.md5")
output_md5=$(awk '{print $1}' "$base/read_B/out_2.md5")
[[ "$input_md5" == 8b4ca4e856e34d537cc31b600392bc3e ]]
if [[ "$input_md5" == "$output_md5" ]]; then
  echo CARD_B_CONTROL_NOT_ESTABLISHED_MD5_EQUAL
  exit 45
fi
echo CARD_B_CONTROL_MD5_DIFFERENT_PASS
ps3cli /c1 /v2 show
date -Is
