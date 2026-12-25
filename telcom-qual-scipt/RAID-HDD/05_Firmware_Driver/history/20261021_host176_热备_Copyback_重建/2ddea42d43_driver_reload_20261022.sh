#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021/driver_reload_20261022_run2
mkdir "$base";mkdir "$base/driver_backup"
exec > >(tee "$base/execution.txt") 2>&1
args=()
finish() {
 local rc=$?
 trap - EXIT
 if [ ! -d /sys/module/ps3stor ] && [ -s "$base/driver_backup/ps3stor.ko" ];then
  echo 'RECOVERY: restoring saved driver'
  insmod "$base/driver_backup/ps3stor.ko" "${args[@]}" || modprobe ps3stor || true
 fi
 printf 'SCRIPT_EXIT_CODE=%s\n' "$rc"
 date -Is > "$base/end.txt"
 printf '%s\n' "$rc" > "$base/script_exit.txt"
 exit "$rc"
}
trap finish EXIT
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
for name in fio ps3cli hdparm stressapptest memtester badblocks;do if pgrep -x "$name" >/dev/null;then echo "STOP: active $name";exit 3;fi;done
[[ $(cat /sys/module/ps3stor/refcnt) == 0 ]]
[[ $(udevadm info --query=path --name=/dev/sda) == */ata* ]]
# Root and mounted filesystem ancestry must contain no target PCI function.
python3 - <<'PY'
import subprocess
from pathlib import Path
mounts=subprocess.check_output(['findmnt','-rn','-o','SOURCE'],text=True).splitlines()
def check(device,seen):
 p=Path('/sys/class/block')/device
 if device in seen:return
 seen.add(device)
 resolved=str(p.resolve())
 if '0000:41:00.0' in resolved or '0000:41:00.1' in resolved:raise SystemExit('STOP: mounted device depends on ps3stor')
 for x in p.joinpath('slaves').glob('*'):check(x.name,seen)
 if (p/'partition').exists():check(p.resolve().parent.name,seen)
for source in mounts:
 if source.startswith('/dev/'):
  check(Path(source).resolve().name,set())
PY
ps3cli /call show all > "$base/live_precheck.txt"
[[ $(grep -c 'Virtual Drives Count  = 0' "$base/live_precheck.txt") == 2 ]]
[[ $(grep -cE '^ *\|65:[0-9]+ .*\|UGood ' "$base/live_precheck.txt") == 12 ]]
installed=$(modinfo -n ps3stor)
printf '%s\n' "$installed" > "$base/driver_backup/original_path.txt"
cp -L -p "$installed" "$base/driver_backup/ps3stor.ko.xz"
xz -t "$base/driver_backup/ps3stor.ko.xz"
xz -dc "$base/driver_backup/ps3stor.ko.xz" > "$base/driver_backup/ps3stor.ko"
sha256sum "$installed" "$base/driver_backup/ps3stor.ko.xz" "$base/driver_backup/ps3stor.ko" > "$base/driver_backup/SHA256SUMS.txt"
[[ $(sha256sum "$installed" | cut -d' ' -f1) == $(sha256sum "$base/driver_backup/ps3stor.ko.xz" | cut -d' ' -f1) ]]
modinfo "$base/driver_backup/ps3stor.ko" > "$base/driver_backup/modinfo_backup.txt"
[[ $(modinfo -F version "$base/driver_backup/ps3stor.ko") == 2.9.0.13 ]]
mkdir "$base/parameters_original"
for p in /sys/module/ps3stor/parameters/*;do
 name=${p##*/};value=$(cat "$p")
 printf '%s\n' "$value" > "$base/parameters_original/$name"
 # g_version_verbose is descriptive metadata, not an operational setting.
 if [[ $name != g_version_verbose ]];then args+=("$name=$value");fi
done
printf '%s\n' "${args[@]}" > "$base/reload_arguments.txt"
snapshot() {
 local phase=$1
 mkdir "$base/$phase"
 local out=$base/$phase
 date -Is > "$out/time.txt"
 cat /proc/sys/kernel/random/boot_id > "$out/boot_id.txt"
 lsmod > "$out/lsmod.txt"
 lspci -Dnnk -s 0000:41:00 > "$out/pci.txt"
 lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT > "$out/lsblk.txt"
 lsscsi > "$out/lsscsi.txt"
 findmnt -rn -o SOURCE,TARGET > "$out/mounts.txt"
 dmesg --time-format iso > "$out/dmesg.txt"
 cp -p /var/log/messages "$out/messages.txt"
 ipmitool sel elist > "$out/sel.txt"
 ipmitool mc info > "$out/bmc.txt"
 if [ -d /sys/module/ps3stor ];then
  modinfo ps3stor > "$out/modinfo.txt"
  ps3cli /call show all > "$out/controllers.txt"
  ps3cli /c1 /vall show all > "$out/vd.txt" || grep -q "VD not found" "$out/vd.txt"
  ps3cli /c1 /e65 /sall show all > "$out/pd.txt"
  mkdir "$out/parameters"
  for p in /sys/module/ps3stor/parameters/*;do cat "$p" > "$out/parameters/${p##*/}";done
 fi
}
snapshot before
sync
udevadm settle
date -Is > "$base/unload_start.txt"
printf 'COMMAND=rmmod ps3stor\n'
set +e
rmmod ps3stor > "$base/unload_output.txt" 2>&1
rc=$?
set -e
cat "$base/unload_output.txt"
printf '%s\n' "$rc" > "$base/unload_exit.txt"
[[ $rc == 0 ]]
[ ! -d /sys/module/ps3stor ]
for bdf in 0000:41:00.0 0000:41:00.1;do [ ! -L "/sys/bus/pci/devices/$bdf/driver" ];done
sleep 5
[ ! -d /sys/module/ps3stor ]
snapshot unloaded
printf 'UNLOAD_FUNCTION=PASS\n' > "$base/unload_result.txt"
date -Is > "$base/load_start.txt"
printf 'COMMAND=insmod %s [saved parameters]\n' "$base/driver_backup/ps3stor.ko"
set +e
insmod "$base/driver_backup/ps3stor.ko" "${args[@]}" > "$base/load_output.txt" 2>&1
rc=$?
set -e
cat "$base/load_output.txt"
printf '%s\n' "$rc" > "$base/load_exit.txt"
[[ $rc == 0 ]]
udevadm settle
sleep 15
[ -d /sys/module/ps3stor ]
[[ $(cat /sys/module/ps3stor/version) == 2.9.0.13 ]]
for bdf in 0000:41:00.0 0000:41:00.1;do [[ $(basename "$(readlink -f "/sys/bus/pci/devices/$bdf/driver")") == ps3stor ]];done
snapshot loaded
journalctl -k -b --since "$(date -d "$(cat "$base/unload_start.txt")" '+%Y-%m-%d %H:%M:%S')" --no-pager -o json > "$base/kernel_test_window.jsonl"
journalctl -b --since "$(date -d "$(cat "$base/unload_start.txt")" '+%Y-%m-%d %H:%M:%S')" --no-pager -o json > "$base/system_test_window.jsonl"
python3 - "$base" <<'PY'
from pathlib import Path
import json,re,sys
p=Path(sys.argv[1]);before=(p/'before/controllers.txt').read_text();after=(p/'loaded/controllers.txt').read_text()
checks={
 'boot_id_unchanged':(p/'before/boot_id.txt').read_bytes()==(p/'loaded/boot_id.txt').read_bytes(),
 'zero_vds_preserved':len(re.findall(r'Virtual Drives Count\s*=\s*0',after))==2,
 'twelve_pds_restored':bool(re.search(r'Physical Drives Count\s*=\s*12',after)),
 'both_controller_functions_optimal':len(re.findall(r'Controller Status\s*=\s*Optimal',after))==2,
 'sel_unchanged':(p/'before/sel.txt').read_bytes()==(p/'loaded/sel.txt').read_bytes(),
}
for item in ('vd','pd'):
 def rows(phase):return [x for x in (p/phase/(item+'.txt')).read_text().splitlines() if re.match(r'^\s*\|[0-9]',x)]
 checks[item+'_configuration_unchanged']=rows('before')==rows('loaded')
for x in (p/'parameters_original').iterdir():
 if x.name=='g_version_verbose':continue
 checks['parameter_'+x.name]=(p/'loaded/parameters'/x.name).read_text().rstrip('\n')==x.read_text().rstrip('\n')
(p/'state_criteria.json').write_text(json.dumps(checks,indent=2))
if not all(checks.values()):print('FAILED_STATE_CRITERIA='+json.dumps({k:v for k,v in checks.items() if not v}));raise SystemExit(8)
PY
printf 'LOAD_FUNCTION=PASS\nLOG_VERDICT=PENDING_REVIEW\n' > "$base/load_result.txt"
echo 'UNLOAD_AND_LOAD_FUNCTION=PASS'
