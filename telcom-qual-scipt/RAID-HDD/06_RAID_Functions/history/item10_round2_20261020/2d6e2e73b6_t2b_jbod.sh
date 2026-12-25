#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item10_os_20261020
out=$base/s2_jbod
mkdir -p "$out"
exec > >(tee "$out/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@" 2>&1 | tee "$out/$label.txt"; local rc=${PIPESTATUS[0]}; set -e; printf 'EXIT_CODE=%s\n' "$rc"; return 0; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
ps3cli /c1 /e0 /s2 show all > "$out/before.txt"
grep -q 'SN *= *PPHA391P' "$out/before.txt"
grep -Eq '\|0:2 *\|22 *\|UGood' "$out/before.txt"
printf '\n=== PHASE C: expose JBOD, repeat attempts ===\n'
run set_jbod ps3cli /c1 /e0 /s2 set jbod
udevadm settle --timeout=20
ps3cli /c1 /e0 /s2 show all > "$out/jbod_state.txt"
grep -Eq '\|0:2 *\|22 *\|JBOD' "$out/jbod_state.txt"
run os_mapping lsblk -dn -o NAME,SERIAL,SIZE,TYPE,MOUNTPOINTS
node=$(lsblk -dn -o NAME,SERIAL | awk '$2=="PPHA391P" {print $1}')
printf 'JBOD_OS_NODE=/dev/%s\n' "$node"
if [ -n "$node" ] && findmnt -rn -S "/dev/$node"; then echo STOP_JBOD_MOUNTED; exit 44; fi
run sel_before_jbod ipmitool sel elist
run set_offline_jbod ps3cli /c1 /e0 /s2 set offline
run set_online_jbod_force ps3cli /c1 /e0 /s2 set online force
ps3cli /c1 /e0 /s2 show all > "$out/jbod_after.txt"
grep -Eq '\|0:2 *\|22 *\|JBOD' "$out/jbod_after.txt"
run sel_after_jbod ipmitool sel elist
diff -u "$out/sel_before_jbod.txt" "$out/sel_after_jbod.txt" > "$out/sel_added_jbod.txt" || true
printf '\nSEL_ADDED_JBOD:\n'; cat "$out/sel_added_jbod.txt"
echo JBOD_ATTEMPTS_EVIDENCE_COMPLETE
