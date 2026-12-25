#!/bin/bash
# One firmware transition; invoke only after operator approval.
set -Eeuo pipefail
export LC_ALL=C
base=${FW_TEST_ROOT:?Set FW_TEST_ROOT to the uploaded run directory}
label=${1:?downgrade01..03 or upgrade01..03}
case "$label" in downgrade0[123]) before=2.7.0.22; target=2.6.0.23; hash=556595b8178ae2b69325ac0374da26864b6d8c9fda85c7aaefbe0807f0bb0383;; upgrade0[123]) before=2.6.0.23; target=2.7.0.22; hash=63c0cc18674c19c62241d5aa16eb6849923f9e4747f95fb8a68aa01f2b576927;; *) exit 2;; esac
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]] || { echo 'STOP: wrong machine'; exit 3; }
# Exclusive lock prevents two firmware rounds from running concurrently.
exec 9>"$base/firmware.lock"
flock -n 9 || { echo 'STOP: firmware test already active'; exit 4; }
for name in fio stressapptest memtester badblocks ps3cli; do
 if pgrep -x "$name" >/dev/null; then echo "STOP: active $name"; exit 5; fi
done
out=$base/$label
mkdir "$out"
exec > >(tee "$out/execution.txt") 2>&1
trap 'rc=$?; printf "EXIT_CODE=%s\n" "$rc"; date -Is > "$out/end.txt"' EXIT
date -Is > "$out/start.txt"
snapshot() {
 local phase=$1
 date -Is > "$out/time_$phase.txt"
 cat /proc/sys/kernel/random/boot_id > "$out/boot_$phase.txt"
 ps3cli /call show all > "$out/controllers_$phase.txt"
 ps3cli /c1 show all > "$out/controller_$phase.txt"
 ps3cli /c1 /vall show all > "$out/vd_$phase.txt"
 ps3cli /c1 /eall /sall show all > "$out/pd_$phase.txt"
 lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$out/lsblk_$phase.txt"
 lsscsi > "$out/lsscsi_$phase.txt"
 dmesg --time-format iso > "$out/dmesg_$phase.txt"
 journalctl -k -b --no-pager -o short-monotonic > "$out/kernel_journal_$phase.txt"
 cp -p /var/log/messages "$out/messages_$phase.txt"
 ipmitool sel elist > "$out/sel_$phase.txt"
 ipmitool sel save "$out/sel_$phase.bin"
 ipmitool mc info > "$out/bmc_info_$phase.txt"
}
version() { sed -n 's/.*Firmware Version *= *//p' "$1" | head -1 | tr -d '\r'; }
state_check() {
 local phase=$1
 grep -q 'Product Name.*3260-10i' "$out/controller_$phase.txt"
 grep -q 'Serial Number.*P02010060AS14347' "$out/controller_$phase.txt"
 grep -q 'Controller Status.*Optimal' "$out/controller_$phase.txt"
 # Only state tokens in table rows; legends are not errors.
 if grep -E '^ *\|' "$out/vd_$phase.txt" "$out/pd_$phase.txt" | grep -Eq '\|(Dgrd|Pdgd|Offln|Rbld|UBad) *\|'; then echo 'STOP: abnormal VD/PD state'; return 1; fi
}
snapshot before
ps3cli /c1 /vall show bgi > "$out/bgi_before.txt"
ps3cli /c1 /vall show init > "$out/init_before.txt"
ps3cli /c1 /vall show cc > "$out/cc_before.txt"
if grep -E "^ *\|[0-9]" "$out/bgi_before.txt" "$out/init_before.txt" "$out/cc_before.txt" | grep -v "Not in Progress" | grep -q .; then echo "STOP: active VD operation"; exit 12; fi
state_check before
[[ $(version "$out/controller_before.txt") == "$before" ]] || { echo 'STOP: unexpected starting firmware'; exit 6; }
image=$base/Image_${target}_RAID-3260-10i.bin
printf '%s  %s\n' "$hash" "$image" | sha256sum -c - | tee "$out/image_hash.txt"
printf 'COMMAND=ps3cli /c1 download file=%s noverchk\n' "$image"
set +e
ps3cli /c1 download "file=$image" noverchk 2>&1 | tee "$out/flash.txt"
rc=${PIPESTATUS[0]}
set -e
printf '%s\n' "$rc" > "$out/flash_exit.txt"
[[ $rc == 0 ]] && grep -Eq 'Status *= *Success' "$out/flash.txt" || { echo 'STOP: firmware download failed'; exit 7; }
printf 'COMMAND=ps3cli /c1 restart\n'
set +e
ps3cli /c1 restart 2>&1 | tee "$out/restart.txt"
rc=${PIPESTATUS[0]}
set -e
printf '%s\n' "$rc" > "$out/restart_exit.txt"
[[ $rc == 0 ]] && grep -Eq 'Status *= *Success' "$out/restart.txt" || { echo 'STOP: controller restart failed'; exit 8; }
sleep 30
snapshot after
state_check after
[[ $(version "$out/controller_after.txt") == "$target" ]] || { echo 'STOP: target firmware not active'; exit 9; }
# lsscsi includes the firmware revision; compare mapping/model without that field.
for phase in before after; do
 awk '{$(NF-1)=""; print}' "$out/lsscsi_$phase.txt" > "$out/scsi_mapping_$phase.txt"
 grep -hE '^ *\|[0-9]|Serial Number|WWN|Media Error Count|Other Error Count|Predictive Failure Count' "$out/vd_$phase.txt" "$out/pd_$phase.txt" > "$out/config_$phase.txt"
done
for item in boot lsblk scsi_mapping config; do
 diff -u "$out/${item}_before.txt" "$out/${item}_after.txt" > "$out/${item}_diff.txt" || { echo "STOP: $item changed"; exit 10; }
done
for item in dmesg kernel_journal messages sel; do
 diff -u "$out/${item}_before.txt" "$out/${item}_after.txt" > "$out/${item}_diff.txt" || [[ $? == 1 ]]
done
printf 'FLASH_AND_STATE=PASS\nOS_LOG_VERDICT=PENDING_REVIEW\nSEL_VERDICT=PENDING_REVIEW\nBMC_LOG_VERDICT=PENDING_COLLECTION\nCASE_VERDICT=PENDING\n' > "$out/result.txt"
echo ROUND_COMPLETE
