#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_prereq_20261020
case_dir=$base/jbod_preconditions
mkdir -p "$case_dir"
exec > >(tee "$case_dir/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; set -e; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
ps3cli /c1 /e0 /s2 show all > "$case_dir/target_before.txt"
grep -q 'SN *= *PPHA391P' "$case_dir/target_before.txt"
grep -Eq '\|0:2 +\|22 +\|GHS' "$case_dir/target_before.txt"
lsblk -dn -o NAME,SERIAL > "$case_dir/block_before.txt"
run remove_hotspare ps3cli /c1 /e0 /s2 delete hotsparedrive
run expose_jbod ps3cli /c1 /e0 /s2 set jbod
udevadm settle --timeout=20
run jbod_state ps3cli /c1 /e0 /s2 show all
run block_mapping lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
lsblk -dn -o NAME,SERIAL > "$case_dir/block_after.txt"
node=$(awk '$2=="PPHA391P" {print $1}' "$case_dir/block_after.txt")
[[ "$node" =~ ^sd[a-z]+$ && "$node" != sda ]] || { echo STOP_JBOD_OS_MAPPING_UNRESOLVED; exit 44; }
[[ $(printf '%s\n' "$node" | wc -l) == 1 ]] || exit 44
printf '%s\n' "$node" > "$case_dir/os_node.txt"
printf 'EXACT_TARGET_NODE=/dev/%s SERIAL=PPHA391P\n' "$node"
run target_udev udevadm info --query=property --name="/dev/$node"
run target_partitions lsblk -p -o NAME,TYPE,FSTYPE,MOUNTPOINTS,SERIAL "/dev/$node"
run swap swapon --show
run md_arrays cat /proc/mdstat
for item in $(lsblk -nr -o NAME "/dev/$node"); do
  printf '\nCHECK_TARGET=/dev/%s\n' "$item"
  if findmnt -rn -S "/dev/$item"; then echo STOP_MOUNTED_TARGET; exit 45; fi
  if swapon --noheadings --raw --show=NAME | grep -Fxq "/dev/$item"; then echo STOP_SWAP_TARGET; exit 46; fi
  if [[ -n $(find "/sys/class/block/$item/holders" -mindepth 1 -maxdepth 1 -printf '%f\n') ]]; then echo STOP_TARGET_HAS_HOLDERS; exit 47; fi
  if fuser -v "/dev/$item"; then echo STOP_TARGET_HAS_OPEN_USERS; exit 48; fi
  if lsof -- "/dev/$item"; then echo STOP_TARGET_HAS_OPEN_HANDLES; exit 49; fi
  printf 'TARGET_NOT_MOUNTED_NO_SWAP_NO_HOLDERS_NO_OPEN_HANDLES\n'
done
run pr_help ps3cli /c1 show patrolread help
run get_config_help ps3cli /c1 get config help
run top_help ps3cli help
echo JBOD_PRECONDITIONS_VERIFIED
