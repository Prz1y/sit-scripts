#!/bin/bash
set -Eeuo pipefail
base=/root/raid10i_supercap_cross_20261021
target=/home/raid10i_supercap_cross_20261021/cardB/in_2
[[ ! -e "$target" ]]
date -Is
export SSHPASS SSH_ASKPASS="$base/askpass_env.sh" SSH_ASKPASS_REQUIRE=force DISPLAY=unused:0
echo 'COMMAND: scp root@10.8.149.176:/home/raid10i_supercap_cross_20261021/cardA/in_1 /home/raid10i_supercap_cross_20261021/cardB/in_2'
scp -o ConnectTimeout=10 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$base/known_hosts_A" root@10.8.149.176:/home/raid10i_supercap_cross_20261021/cardA/in_1 "$target"
echo SCP_EXIT_CODE=0
[[ $(stat -c %s "$target") == 17179869184 ]]
stat -c '%n %s bytes' "$target"
md5sum "$target" | tee "$base/in_2.md5"
date -Is
