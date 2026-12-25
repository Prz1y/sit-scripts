#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item10_os_20261020
out=$base/baseline
mkdir -p "$out"
exec > >(tee "$out/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$out/$label.txt"; printf 'EXIT_CODE=%s\n' "${PIPESTATUS[0]}"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
if ps -eo comm= | awk '/^(fio|badblocks|memtester|stressapptest)$/ {found=1} END{exit !found}'; then exit 42; fi
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]'; then echo STOP_DATA_DISK_MOUNTED; exit 43; fi
run identity hostname; dmidecode -s system-serial-number
run controllers ps3cli show
run ctrl_props ps3cli /c1 show all
for s in 0 1 2 3 4 5 6 7; do run "pd_s$s" ps3cli /c1 /e0 /s$s show all; done
run vds ps3cli /c1 /vall show all
for op in bgi cc init; do run "bg_$op" ps3cli /c1 /vall show "$op"; done
run bg_erase ps3cli /c1 /e0 /sall show erase
run bg_rebuild ps3cli /c1 /e0 /sall show rebuild
run patrolread ps3cli /c1 show patrolread
run sel ipmitool sel elist
run lsscsi lsscsi
run lsblk lsblk -S -o NAME,HCTL,SIZE,TYPE,VENDOR,MODEL,SERIAL,WWN
run mounts findmnt -rn -o SOURCE,TARGET,FSTYPE
run swap swapon --show
run mdstat cat /proc/mdstat
run dm_ls dmsetup ls
run excluded_c3 ps3cli /c3 /vall show all
echo BASELINE_COMPLETE
