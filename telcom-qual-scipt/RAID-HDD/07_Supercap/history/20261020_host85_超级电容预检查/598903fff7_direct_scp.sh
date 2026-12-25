set -Eeuo pipefail
base=/root/raid10i_supercap_20261020
target=/home/raid10i_supercap_20261020/cardA/in_1
if [[ -e "$target" ]]; then mv -n "$target" "$target.partial_relay_$(date +%Y%m%d_%H%M%S)"; fi
date -Is
export SSHPASS SSH_ASKPASS="$base/askpass_env.sh" SSH_ASKPASS_REQUIRE=force DISPLAY=unused:0
echo 'COMMAND: scp -o StrictHostKeyChecking=yes -o UserKnownHostsFile=known_hosts_source root@10.8.149.85:/home/raid10i_supercap_20261020/cardA/in_1 /home/raid10i_supercap_20261020/cardA/in_1'
scp -o ConnectTimeout=10 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$base/known_hosts_source" root@10.8.149.85:/home/raid10i_supercap_20261020/cardA/in_1 "$target"
echo SCP_EXIT_CODE=0
stat -c '%n %s bytes' "$target"
md5sum "$target"
date -Is
