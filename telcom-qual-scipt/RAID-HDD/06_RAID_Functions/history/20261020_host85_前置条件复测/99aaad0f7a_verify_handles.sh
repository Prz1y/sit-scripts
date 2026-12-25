#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_prereq_20261020
case_dir=$base/jbod_preconditions
exec > >(tee "$case_dir/handles_terminal.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
node=$(lsblk -dn -o NAME,SERIAL | awk '$2=="PPHA391P" {print $1}')
[[ "$node" =~ ^sd[a-z]+$ && "$node" != sda ]] || exit 44
udevadm info --query=property --name="/dev/$node" | tee "$case_dir/udev_verified.txt"
grep -q '^ID_SERIAL_SHORT=PPHA391P$' "$case_dir/udev_verified.txt"
grep -q 'ID_PATH=pci-0000:41:00.1-' "$case_dir/udev_verified.txt"
printf 'VERIFIED_NODE=/dev/%s\n' "$node"
printf '%s\n' "$node" > "$case_dir/os_node.txt"
lsblk -p -o NAME,TYPE,FSTYPE,MOUNTPOINTS,SERIAL "/dev/$node"
swapon --show
cat /proc/mdstat
for item in $(lsblk -nr -o NAME "/dev/$node"); do
  printf '\nCHECK_TARGET=/dev/%s\n' "$item"
  if findmnt -rn -S "/dev/$item"; then echo STOP_MOUNTED; exit 45; fi
  if swapon --noheadings --raw --show=NAME | grep -Fxq "/dev/$item"; then echo STOP_SWAP; exit 46; fi
  if [[ -n $(find "/sys/class/block/$item/holders" -mindepth 1 -maxdepth 1 -printf '%f\n') ]]; then echo STOP_HOLDERS; exit 47; fi
  if fuser -v "/dev/$item"; then echo STOP_OPEN_USERS; exit 48; fi
  if lsof -- "/dev/$item"; then echo STOP_OPEN_HANDLES; exit 49; fi
  echo VERIFIED_NO_MOUNT_SWAP_HOLDERS_OPEN_HANDLES
done
ps3cli /c1 show prcorrectunconfiguredareas
ps3cli /c1 get config file="$base/baseline/controller_config_backup"
ls -l "$base/baseline/controller_config_backup"*
