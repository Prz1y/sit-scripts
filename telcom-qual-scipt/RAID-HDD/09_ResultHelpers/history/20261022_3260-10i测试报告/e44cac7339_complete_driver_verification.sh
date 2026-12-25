#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3stor_reload_20261013_1615
start=$(date -d "$(cat "$base/unload_start.txt")" '+%Y-%m-%d %H:%M:%S')
end=$(date '+%Y-%m-%d %H:%M:%S')
journalctl -k -b --since "$start" --until "$end" --no-pager -o json > "$base/kernel_test_window.jsonl"
journalctl -b --since "$start" --until "$end" --no-pager -o json > "$base/system_test_window.jsonl"
[[ $(cat "$base/unload_exit.txt") == 0 ]]
[[ $(cat "$base/load_exit.txt") == 0 ]]
[ -d /sys/module/ps3stor ]
[[ $(cat /sys/module/ps3stor/version) == 2.9.0.13 ]]
python3 - "$base" <<'PY'
from pathlib import Path
import json,re,sys
p=Path(sys.argv[1]);before=(p/'before/controllers.txt').read_text();after=(p/'loaded/controllers.txt').read_text()
checks={
 'boot_id_unchanged':(p/'before/boot_id.txt').read_bytes()==(p/'loaded/boot_id.txt').read_bytes(),
 'four_vds_restored':bool(re.search(r'Virtual Drives Count\s*=\s*4',after)),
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
printf 'UNLOAD_FUNCTION=PASS
LOAD_FUNCTION=PASS
STATE=PASS
LOG_VERDICT=PENDING_REVIEW
' > "$base/verified_functions.txt"
echo 'UNLOAD_AND_LOAD_FUNCTION=PASS'
