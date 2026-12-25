#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item10_os_85_20261014
out="$base/command/MEMBER/slot0"
mkdir -p "$out"
if [[ ! -e "$base/member_setup_initial" ]];then cp -a "$out" "$base/member_setup_initial";fi
exec > >(tee "$out/offline_step_terminal.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
run(){ local label=$1;shift;printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n';ps3cli "$@" | tee "$out/$label.txt";grep -Eq '^ *Status *= *Success' "$out/$label.txt"; }
ps3cli /c1 /vall show all > "$out/setup_empty_vds.txt" || true
grep -q 'Description = VD not found' "$out/setup_empty_vds.txt"
run setup_target_identity /c1 /e0 /s0 show all
grep -q 'SN *= *PPH9YBXP' "$out/setup_target_identity.txt"
grep -Eq '\|0:0 *\|[0-9]+ *\|UGood' "$out/setup_target_identity.txt"
# Target already UGood after the first setup attempt.
run create_fixture /c1 add vd r1 drives=0:0-1 size=16GB name=I10_SINGLE_R1 pdcache=off WT nora strip=64 SectorSize=512
run autobgi_off /c1 /v0 set autobgi=off
run fixture_init /c1 /v0 start init
sleep 5
run fixture_init_readback /c1 /v0 show init
grep -q 'Not in Progress' "$out/fixture_init_readback.txt"
run configured_spare /c1 /e0 /s2 add hotsparedrive
run spare_readback /c1 /e0 /s2 show all
grep -Eq '\|0:2 *\|[0-9]+ *\|GHS' "$out/spare_readback.txt"
run reserve_support_disks /c1 add vd r0 drives=0:3-7 size=1GB name=I10_RESERVED pdcache=off WT nora strip=64 SectorSize=512
run controller_before_pause /c1 show all
grep -q 'Auto Rebuild *= *On' "$out/controller_before_pause.txt"
run pause_autorebuild_for_observation /c1 set autorebuild=off
run controller_after_pause /c1 show all
grep -q 'Auto Rebuild *= *Off' "$out/controller_after_pause.txt"
run before_pd /c1 /e0 /s0 show all
run before_vd /c1 /v0 show all
grep -Eq '\|0:0 *\|[0-9]+ *\|Online' "$out/before_pd.txt"
ipmitool sel elist > "$out/sel_before.txt"
run offline /c1 /e0 /s0 set offline
run after_offline_pd /c1 /e0 /s0 show all
run after_offline_vd /c1 /v0 show all
run spare_after_offline /c1 /e0 /s2 show all
ipmitool sel elist > "$out/sel_after_offline.txt"
printf '\nSTATE_SUMMARY\n';grep -E '\|0:0|SN *=' "$out/after_offline_pd.txt";grep -E '\|0/0' "$out/after_offline_vd.txt";grep -E '\|0:2' "$out/spare_after_offline.txt"
printf '\nSEL_ADDED\n';diff -u "$out/sel_before.txt" "$out/sel_after_offline.txt" || true
date -Is > "$out/offline_observed_at.txt"
echo WAIT_OPERATOR_LED_BMC_MEMBER_SLOT0_OFFLINE_AUTOREBUILD_PAUSED > "$base/STATUS.txt"