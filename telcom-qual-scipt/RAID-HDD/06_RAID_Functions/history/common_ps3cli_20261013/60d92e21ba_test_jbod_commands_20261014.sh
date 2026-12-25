#!/bin/bash
set -u
export LC_ALL=C
base=/root/ps3cli_remaining_20261014
exec > >(tee "$base/jbod_terminal_raw.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]] || exit 3
ps3cli /c1 /e65 /s7 show all > "$base/work/slot7_pre_jbod.txt"
grep -Eq '\|65:7 *\|26 *\|UGood *\|' "$base/work/slot7_pre_jbod.txt" || exit 4
printf '\n[%s] SET_JBOD\n' "$(date -Is)"
ps3cli /c1 /e65 /s7 set jbod | tee "$base/work/jbod_set.txt"
ps3cli /c1 /e65 /s7 show all | tee "$base/work/jbod_before_tests.txt"
printf '\n[%s] JBOD_ERASE\n' "$(date -Is)"
ps3cli /c1 /e65 /s7 start erase simple | tee "$base/work/jbod_erase_start.txt"
echo "${PIPESTATUS[0]}" > "$base/work/jbod_erase_start.exit"
ps3cli /c1 /e65 /s7 show erase | tee "$base/work/jbod_erase_status.txt"
printf '\nSANITIZE_HELP\n';ps3cli /c1 /e65 /s7 start sanitize help
printf '\n[%s] PATROL_CONCURRENCY\n' "$(date -Is)"
ps3cli /c1 set patrolread maxconcurrentpd=12 | tee "$base/work/patrol_set_12.txt"
ps3cli /c1 start patrolread | tee "$base/work/jbod_patrol_start.txt"
sleep 10
ps3cli /c1 /e65 /sall show patrolread | tee "$base/work/jbod_patrol_status.txt"
ps3cli /c1 abort patrolread | tee "$base/work/jbod_patrol_abort.txt"
ps3cli /c1 set patrolread maxconcurrentpd=4 | tee "$base/work/patrol_restore_4.txt"
ps3cli /c1 /e65 /s7 show all > "$base/work/jbod_after_tests.txt"
ipmitool sel elist | tee "$base/work/sel_after_jbod.txt"