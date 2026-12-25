#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=${DISK_FW_ROOT:?};label=${1:?}
case "$label" in downgrade0[123]) before=LVGAWHA2;target=PPGAWD07;hash=b25df7e144d9c29d272e372d5e53b333d68f48f750754a03419e1a5c1c856b7d;; upgrade0[123]) before=PPGAWD07;target=LVGAWHA2;hash=c323af3784129a7ddf01616ac4003b967895cf627e2d06d647f782ac8478b560;; *) exit 2;; esac
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
exec 9>"$base/test.lock";flock -n 9 || exit 3
for name in fio hdparm ps3cli stressapptest memtester; do if pgrep -x "$name" >/dev/null;then exit 4;fi;done
out=$base/$label;mkdir "$out"
exec > >(tee "$out/execution.txt") 2>&1
trap 'rc=$?; printf "EXIT_CODE=%s\n" "$rc";date -Is > "$out/end.txt"' EXIT
date -Is > "$out/start.txt"
snapshot() {
 local phase=$1
 smartctl -x -j -d sat /dev/sdc > "$out/smartctl_$phase.json"
 smartctl -x -d sat /dev/sdc > "$out/smartctl_$phase.txt"
 /root/diskfw_vendor_package_20261013_1523/bin/hdparm954 -I /dev/sdc > "$out/identify_$phase.txt"
 ps3cli /c1 /e65 /s6 show all > "$out/disk_$phase.txt"
 ps3cli /c1 show > "$out/controller_$phase.txt"
 lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$out/lsblk_$phase.txt"
 lsscsi > "$out/lsscsi_$phase.txt"
 cat /proc/sys/kernel/random/boot_id > "$out/boot_$phase.txt"
 dmesg --time-format iso > "$out/dmesg_$phase.txt"
 cp -p /var/log/messages "$out/messages_$phase.txt"
 ipmitool sel elist > "$out/sel_$phase.txt"
 ipmitool mc info > "$out/bmc_$phase.txt"
}
snapshot before
python3 - "$out/smartctl_before.json" "$before" <<'PY'
import json,sys
x=json.load(open(sys.argv[1]));assert x['serial_number']=='66JP6XEL';assert x['firmware_version']==sys.argv[2];assert x['smart_status']['passed'];assert x['ata_smart_error_log']['extended']['count']==0
PY
if findmnt -rn -S /dev/sdc | grep -q .;then echo 'STOP: target mounted';exit 5;fi
image=$base/$target.fst
printf '%s  %s\n' "$hash" "$image" | sha256sum -c - > "$out/image_hash.txt"
printf 'DOCUMENT_METHOD=/root/diskfw_vendor_package_20261013_1523/bin/hdparm954 --fwdownload %s --yes-i-know-what-i-am-doing --please-destroy-my-drive /dev/sdc\n' "$image"
set +e
/root/diskfw_vendor_package_20261013_1523/bin/hdparm954 --fwdownload "$image" --yes-i-know-what-i-am-doing --please-destroy-my-drive /dev/sdc 2>&1 | tee "$out/download.txt"
rc=${PIPESTATUS[0]}
set -e
printf '%s\n' "$rc" > "$out/download_exit.txt"
sleep 30
snapshot after
[[ $rc == 0 ]] || { echo 'STOP: documented hdparm download failed';exit 6; }
python3 - "$out" "$target" <<'PY'
from pathlib import Path
import json,sys
p=Path(sys.argv[1]);a=json.loads((p/'smartctl_before.json').read_text());b=json.loads((p/'smartctl_after.json').read_text());assert b['serial_number']=='66JP6XEL';assert b['firmware_version']==sys.argv[2];assert b['smart_status']['passed'];assert b['ata_smart_error_log']['extended']['count']==0
for item in ('boot','lsblk'):
 assert (p/(item+'_before.txt')).read_bytes()==(p/(item+'_after.txt')).read_bytes()
(p/'result.json').write_text(json.dumps({'firmware':'PASS','smart':'PASS','logs':'PENDING_REVIEW'},indent=2))
PY
echo ROUND_COMPLETE
