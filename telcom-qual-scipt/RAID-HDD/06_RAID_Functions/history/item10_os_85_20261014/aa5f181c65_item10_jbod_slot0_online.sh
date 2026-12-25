#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item10_os_85_20261014
out="$base/command/JBOD/slot0"
exec > >(tee "$out/online_step_terminal.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
ps3cli /c1 /e0 /s0 show all > "$out/before_online_pd.txt"
grep -q 'SN *= *PPH9YBXP' "$out/before_online_pd.txt"
grep -Eq '\|0:0 *\|[0-9]+ *\|JBOD' "$out/before_online_pd.txt"
ipmitool sel elist > "$out/sel_before_online.txt"
printf 'COMMAND=ps3cli /c1 /e0 /s0 set online\n'
set +e
ps3cli /c1 /e0 /s0 set online > "$out/online_command.txt" 2>&1
rc=$?
set -e
cat "$out/online_command.txt";echo "$rc" > "$out/online_command.exit"
if grep -q "Use 'force' option to confirm" "$out/online_command.txt";then
 printf 'COMMAND=ps3cli /c1 /e0 /s0 set online force\n'
 set +e
 ps3cli /c1 /e0 /s0 set online force > "$out/online_force_command.txt" 2>&1
 rc=$?
 set -e
 cat "$out/online_force_command.txt";echo "$rc" > "$out/online_force_command.exit"
fi
ps3cli /c1 /e0 /s0 show all > "$out/after_online_pd.txt"
ipmitool sel elist > "$out/sel_after_online.txt"
printf '\nSTATE_READBACK\n';grep -E '\|0:0|SN *=' "$out/after_online_pd.txt"
printf '\nSEL_ADDED\n';diff -u "$out/sel_before_online.txt" "$out/sel_after_online.txt" || true
date -Is > "$out/online_observed_at.txt"
echo WAIT_OPERATOR_LED_BMC_JBOD_SLOT0_AFTER_ONLINE > "$base/STATUS.txt"