#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item10_os_85_20261014
out="$base/command/UG/slot1"
mkdir -p "$out"
exec > >(tee "$out/offline_step_terminal.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
ps3cli /c1 /vall show all > "$out/setup_vds_before.txt"
grep -q 'ITEM10_MEMBER' "$out/setup_vds_before.txt"
grep -q 'ITEM10_RESERVED' "$out/setup_vds_before.txt"
ps3cli /c1 /e0 /s2 show rebuild > "$out/setup_rebuild_before.txt"
grep -q 'Not in Progress' "$out/setup_rebuild_before.txt"
# Release only this test's disposable volumes to prepare the UG-state matrix.
ps3cli /c1 /v0 del force > "$out/setup_delete_member_fixture.txt"
grep -Eq '^ *Status *= *Success' "$out/setup_delete_member_fixture.txt"
ps3cli /c1 /v1 del force > "$out/setup_delete_reserved_fixture.txt"
grep -Eq '^ *Status *= *Success' "$out/setup_delete_reserved_fixture.txt"
ps3cli /c1 set rebuildrate=30 > "$out/setup_restore_rate.txt"
grep -Eq '^ *Status *= *Success' "$out/setup_restore_rate.txt"
ps3cli /c1 /e0 /s0 abort locate > "$out/setup_locate_off.txt" || true
ps3cli /c1 /e0 /s1 show all > "$out/before_pd.txt"
grep -q 'SN *= *PPHA8U6P' "$out/before_pd.txt"
grep -Eq '\|0:1 *\|[0-9]+ *\|UGood' "$out/before_pd.txt"
ipmitool sel elist > "$out/sel_before.txt"
date -Is > "$out/start.txt"
printf 'COMMAND=ps3cli /c1 /e0 /s1 set offline\n'
set +e
ps3cli /c1 /e0 /s1 set offline > "$out/offline_command.txt" 2>&1
rc=$?
set -e
cat "$out/offline_command.txt";echo "$rc" > "$out/offline_command.exit"
ps3cli /c1 /e0 /s1 show all > "$out/after_offline_pd.txt"
ipmitool sel elist > "$out/sel_after_offline.txt"
printf '\nSTATE_READBACK\n';grep -E '\|0:1|SN *=' "$out/after_offline_pd.txt"
printf '\nSEL_ADDED\n';diff -u "$out/sel_before.txt" "$out/sel_after_offline.txt" || true
echo WAIT_OPERATOR_LED_BMC_UG_SLOT1_AFTER_OFFLINE > "$base/STATUS.txt"