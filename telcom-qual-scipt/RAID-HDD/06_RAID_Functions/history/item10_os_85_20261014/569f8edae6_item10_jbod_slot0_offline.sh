#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item10_os_85_20261014
out="$base/command/JBOD/slot0"
mkdir -p "$out"
exec > >(tee "$out/offline_step_terminal.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
ps3cli /c1 /e0 /s0 show all > "$out/before_setup_pd.txt"
grep -q 'SN *= *PPH9YBXP' "$out/before_setup_pd.txt"
grep -Eq '\|0:0 *\|[0-9]+ *\|UGood' "$out/before_setup_pd.txt"
printf 'SETUP_COMMAND=ps3cli /c1 /e0 /s0 set jbod\n'
ps3cli /c1 /e0 /s0 set jbod > "$out/setup_jbod.txt"
cat "$out/setup_jbod.txt"
grep -Eq '^ *Status *= *Success' "$out/setup_jbod.txt"
ps3cli /c1 /e0 /s0 show all > "$out/before_pd.txt"
grep -Eq '\|0:0 *\|[0-9]+ *\|JBOD' "$out/before_pd.txt"
ipmitool sel elist > "$out/sel_before.txt"
date -Is > "$out/start.txt"
printf 'COMMAND=ps3cli /c1 /e0 /s0 set offline\n'
set +e
ps3cli /c1 /e0 /s0 set offline > "$out/offline_command.txt" 2>&1
rc=$?
set -e
cat "$out/offline_command.txt";echo "$rc" > "$out/offline_command.exit"
ps3cli /c1 /e0 /s0 show all > "$out/after_offline_pd.txt"
ipmitool sel elist > "$out/sel_after_offline.txt"
printf '\nSTATE_READBACK\n';grep -E '\|0:0|SN *=' "$out/after_offline_pd.txt"
printf '\nSEL_ADDED\n';diff -u "$out/sel_before.txt" "$out/sel_after_offline.txt" || true
echo WAIT_OPERATOR_LED_BMC_JBOD_SLOT0_AFTER_OFFLINE > "$base/STATUS.txt"