#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=${DISK_FW_ROOT:?}
label=${1:?}
case "$label" in downgrade0[123]) before=LVGAWHA2; target=PPGAWD07; hash=b25df7e144d9c29d272e372d5e53b333d68f48f750754a03419e1a5c1c856b7d;; upgrade0[123]) before=PPGAWD07; target=LVGAWHA2; hash=c323af3784129a7ddf01616ac4003b967895cf627e2d06d647f782ac8478b560;; *) exit 2;; esac
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]] || exit 3
exec 9>"$base/test.lock"; flock -n 9 || exit 4
for name in fio ps3cli stressapptest memtester badblocks; do if pgrep -x "$name" >/dev/null; then echo "STOP: active $name"; exit 5; fi; done
out=$base/$label; mkdir "$out"
exec > >(tee "$out/execution.txt") 2>&1
trap 'rc=$?; printf "EXIT_CODE=%s\n" "$rc"; date -Is > "$out/end.txt"' EXIT
date -Is > "$out/start.txt"
capture_cli() {
 local dest=$1; shift
 local attempt
 for attempt in 1 2 3; do
  if ps3cli "$@" > "$dest.attempt$attempt"; then cp -p "$dest.attempt$attempt" "$dest"; return 0; fi
  sleep 10
 done
 cp -p "$dest.attempt3" "$dest"
 return 1
}
snapshot() {
 local phase=$1
 date -Is > "$out/time_$phase.txt"
 cat /proc/sys/kernel/random/boot_id > "$out/boot_$phase.txt"
 capture_cli "$out/controllers_$phase.txt" /call show all
 capture_cli "$out/disk_$phase.txt" /c1 /e65 /s6 show all
 capture_cli "$out/smart_$phase.txt" /c1 /e65 /s6 show smart
 python3 "$base/decode_smart.py" "$out/smart_$phase.txt" "$out/smart_$phase.json" > /dev/null
 set +e
 smartctl -x -j -d sat /dev/sdc > "$out/smartctl_$phase.json"
 smart_rc=$?
 smartctl -x -d sat /dev/sdc > "$out/smartctl_$phase.txt"
 set -e
 printf '%s\n' "$smart_rc" > "$out/smartctl_${phase}_exit.txt"
 [[ $((smart_rc & 7)) == 0 ]] || { echo 'STOP: SMART read failed'; return 1; }
 capture_cli "$out/vd_$phase.txt" /c1 /vall show all
 capture_cli "$out/pd_$phase.txt" /c1 /e65 /sall show all
 lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$out/lsblk_$phase.txt"
 lsscsi > "$out/lsscsi_$phase.txt"
 awk '{$(NF-1)=""; print}' "$out/lsscsi_$phase.txt" > "$out/scsi_mapping_$phase.txt"
 dmesg --time-format iso > "$out/dmesg_$phase.txt"
 cp -p /var/log/messages "$out/messages_$phase.txt"
 ipmitool sel elist > "$out/sel_$phase.txt"
 ipmitool mc info > "$out/bmc_$phase.txt"
}
version() { sed -n 's/.*Firmware Revision *= *//p' "$1" | head -1 | tr -d '\r'; }
snapshot before
grep -q 'SN *= *66JP6XEL' "$out/disk_before.txt"
grep -q 'Model Number *= *WUH722424ALE604' "$out/disk_before.txt"
[[ $(version "$out/disk_before.txt") == "$before" ]] || { echo 'STOP: unexpected initial firmware'; exit 6; }
for op in bgi init cc; do
 ps3cli /c1 /vall show "$op" > "$out/${op}_before.txt"
 if grep -E '^ *\|[0-9]' "$out/${op}_before.txt" | grep -v 'Not in Progress' | grep -q .; then echo 'STOP: active VD operation'; exit 7; fi
done
image=$base/$target.fst
printf '%s  %s\n' "$hash" "$image" | sha256sum -c - > "$out/image_hash.txt"
printf 'COMMAND=ps3cli /c1 /e65 /s6 download src=%s mode=7\n' "$image"
set +e
ps3cli /c1 /e65 /s6 download "src=$image" mode=7 2>&1 | tee "$out/download.txt"
rc=${PIPESTATUS[0]}
set -e
printf '%s\n' "$rc" > "$out/download_exit.txt"
sleep 30
set +e
ps3cli /c1 /e65 /s6 download status > "$out/download_status.txt"
status_rc=$?
set -e
printf '%s\n' "$status_rc" > "$out/download_status_exit.txt"
snapshot after
[[ $rc == 0 ]] && grep -Eq 'Status *= *Success' "$out/download.txt" || { echo 'STOP: physical drive download failed'; exit 8; }
[[ $(version "$out/disk_after.txt") == "$target" ]] || { echo 'STOP: target firmware not active'; exit 9; }
python3 - "$out" <<'PY'
from pathlib import Path
import json,re,sys
p=Path(sys.argv[1])
a=json.loads((p/'smart_before.json').read_text())['attributes'];b=json.loads((p/'smart_after.json').read_text())['attributes']
checks={}
for phase in ('before','after'):
 data=json.loads((p/('smartctl_'+phase+'.json')).read_text())
 checks['smartctl_health_'+phase]=data.get('smart_status',{}).get('passed') is True
 checks['smartctl_serial_'+phase]=data.get('serial_number')=='66JP6XEL'
for key in ('5','184','196','197','198','199','188'):
 checks['smart_'+key+'_unchanged']=key in a and key in b and a[key]['raw']==b[key]['raw']
for phase in ('before','after'):
 text=(p/('disk_'+phase+'.txt')).read_text()
 checks['serial_'+phase]=bool(re.search(r'SN\s*=\s*66JP6XEL',text))
 checks['jbod_'+phase]=bool(re.search(r'\|65:6\s*\|25\s*\|JBOD\s*\|',text))
 for key in ('Media Error Count','Other Error Count','Predictive Failure Count'):
  checks[key+'_'+phase]=bool(re.search(re.escape(key)+r'\s*=\s*0\b',text))
for item in ('boot','lsblk','scsi_mapping'):
 checks[item+'_unchanged']=(p/(item+'_before.txt')).read_bytes()==(p/(item+'_after.txt')).read_bytes()
# Stable VD/PD table rows omit the intended physical-drive firmware change.
for item in ('vd','pd'):
 def rows(phase):return [s for s in (p/(item+'_'+phase+'.txt')).read_text().splitlines() if re.match(r'^\s*\|[0-9]',s)]
 checks[item+'_table_unchanged']=rows('before')==rows('after')
(p/'state_smart_criteria.json').write_text(json.dumps(checks,indent=2))
if not all(checks.values()):print('STOP: failed criteria',json.dumps({k:v for k,v in checks.items() if not v}));raise SystemExit(10)
PY
for item in dmesg messages sel; do diff -u "$out/${item}_before.txt" "$out/${item}_after.txt" > "$out/${item}_diff.txt" || [[ $? == 1 ]]; done
printf 'FIRMWARE_AND_STATE=PASS\nSMART=PASS\nLOG_REVIEW=PENDING\n' > "$out/result.txt"
echo ROUND_COMPLETE
