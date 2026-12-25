#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_prereq_20261020
case_dir=$base/erase_prerequisites
mkdir -p "$case_dir"
exec > >(tee "$case_dir/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; set -e; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
node=$(lsblk -dn -o NAME,SERIAL | awk '$2=="PPHA391P" {print $1}')
[[ "$node" =~ ^sd[a-z]+$ && "$node" != sda ]] || exit 44
udevadm info -q property -n "/dev/$node" > "$case_dir/target_identity.txt"
grep -q '^ID_SERIAL_SHORT=PPHA391P$' "$case_dir/target_identity.txt"
grep -q 'ID_PATH=pci-0000:41:00.1-' "$case_dir/target_identity.txt"
for item in $(lsblk -nr -o NAME "/dev/$node"); do
  if findmnt -rn -S "/dev/$item"; then exit 45; fi
  if swapon --noheadings --raw --show=NAME | grep -Fxq "/dev/$item"; then exit 46; fi
  [[ -z $(find "/sys/class/block/$item/holders" -mindepth 1 -maxdepth 1 -printf '%f\n') ]] || exit 47
  if fuser -v "/dev/$item"; then exit 48; fi
  if lsof -- "/dev/$item"; then exit 49; fi
done
run eligible_jbod ps3cli /c1 /e0 /s2 show all
grep -Eq '\|0:2 +\|22 +\|JBOD' "$case_dir/eligible_jbod.txt"
started=0
if run no_handles_jbod_attempt ps3cli /c1 /e0 /s2 start erase simple; then started=1; fi
if [[ $started == 0 ]]; then
  hctl=$(basename "$(readlink -f "/sys/class/block/$node/device")")
  pci_path=$(readlink -f "/sys/class/block/$node/device")
  [[ "$hctl" == 9:2:2:0 && "$pci_path" == *'/0000:41:00.1/host9/'* ]] || exit 50
  printf '\n[%s] [root@localhost ~]# echo 1 > /sys/class/block/%s/device/delete\n' "$(date -Is)" "$node"
  printf '1\n' > "/sys/class/block/$node/device/delete"
  printf 'EXIT_CODE=0\n'
  [[ ! -e "/sys/class/block/$node" ]] || exit 51
  run firmware_still_jbod ps3cli /c1 /e0 /s2 show
  if run detached_jbod_attempt ps3cli /c1 /e0 /s2 start erase simple; then started=1; fi
  printf '\n[%s] [root@localhost ~]# echo "2 2 0" > /sys/class/scsi_host/host9/scan\n' "$(date -Is)"
  printf '2 2 0\n' > /sys/class/scsi_host/host9/scan
  printf 'EXIT_CODE=0\n'
  udevadm settle --timeout=20
fi
if [[ $started == 0 ]]; then
  run release_jbod_configuration ps3cli /c1 /e0 /s2 set good force
  run ready_for_erase ps3cli /c1 /e0 /s2 show all
  grep -q 'SN *= *PPHA391P' "$case_dir/ready_for_erase.txt"
  grep -Eq '\|0:2 +\|22 +\|UGood' "$case_dir/ready_for_erase.txt"
  run prepared_erase_start ps3cli /c1 /e0 /s2 start erase simple
  grep -Eq 'Status *= *Success' "$case_dir/prepared_erase_start.txt"
  started=1
fi
sleep 8
run running_erase ps3cli /c1 /e0 /s2 show erase
grep -q 'In Progress' "$case_dir/running_erase.txt"
run stop_erase ps3cli /c1 /e0 /s2 abort erase
sleep 2
run stopped_erase ps3cli /c1 /e0 /s2 show erase
grep -q 'Not in Progress' "$case_dir/stopped_erase.txt"
run return_jbod ps3cli /c1 /e0 /s2 set jbod
udevadm settle --timeout=20
run jbod_restored ps3cli /c1 /e0 /s2 show all
grep -Eq '\|0:2 +\|22 +\|JBOD' "$case_dir/jbod_restored.txt"
run final_block_mapping lsblk -S -o NAME,HCTL,TYPE,VENDOR,MODEL,SERIAL,WWN
run events ps3cli /c1 show events type=latest count=25
echo PREPARED_ERASE_START_RUN_STOP_RESTORE_VERIFIED
