import ast
import hashlib
import importlib.util
import json
from pathlib import Path
import zipfile

p = Path(__file__).parent
script = p / 'collect_raid_redfish.py'
tree = ast.parse(script.read_text(encoding='utf-8'))
assert [k.value.value for n in ast.walk(tree) if isinstance(n, ast.Call)
        for k in n.keywords if k.arg == 'method' and isinstance(k.value, ast.Constant)] == ['GET']
spec = importlib.util.spec_from_file_location('collector', script)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
with zipfile.ZipFile(r'D:\working2\2026\6月\众星微3260-10i测试结果\zips\redfish测试结果.zip') as archive:
    inventory = json.loads(archive.read('raid_full.json'))
    keys = {key for path, key, value in mod.walk(inventory['Information'][0]) if mod.populated(value)}
    assert {'Manufacturer', 'SerialNumber', 'Model', 'FirmwareVersion', 'Health'}.issubset(keys)
    try:
        json.loads(archive.read('redfish.txt'))
        historical_note = 'Historical standard storage text parsed successfully.'
    except json.JSONDecodeError:
        historical_note = 'Historical redfish.txt is malformed JSON and was excluded from JSON replay; the valid historical raid_full.json was replayed.'
report = json.loads((p / 'verified_replay_20261010_151118' / 'results.json').read_text(encoding='utf-8'))
assert report['overall'] == 'PENDING' and report['counts'] == {'PENDING_CAPTURE': 10}
assert len(report['results']) == 10
summary = f'''# RAID 3260-10i Redfish test - 2026-10-10

Status: PENDING. Live collection at 15:11 Asia/Shanghai returned no RAID controllers; all ten case fields remain pending.

## Completed work

Original script (unchanged): D:\working2\脚本汇总\04-硬件检查\query_bbu_model.py
Extended collector: {script}
The collector validates target identity, captures the OEM RAID inventory, follows standard storage/controller/volume links, and separates exact fields from candidate aliases. Credentials come from environment variables; the runner uses the existing authorized 10i launcher configuration.

Only BMC HTTP GET was used. No OS connection, power/configuration operation, session creation, active-test log access, or automatic polling/retry was performed.

## Live result

Identity matched the expected 10i system QMR805KC0006A. PowerState=On. Two preliminary GETs checked root/system identity; the collection performed three GETs, all HTTP 200:

- /redfish/v1/Systems/1
- /redfish/v1/Systems/1/Oem/Chinatelecom/Inventory/RAID: Information=[]
- /redfish/v1/Systems/1/Storages: Members=[], Members@odata.count=0

No controller links were returned, so no controller, volume, or capacitance subresource could be queried. HTTP 200 alone is not a PASS.

Pending fields: Manufacturer, SerialNumber, Model, FirmwareVersion, RAIDName, ControllerName, Size, BBUModel, BBUHealth, Health.

Raw evidence: {p / 'run_20261010_151118'}
Replay field table: {p / 'verified_replay_20261010_151118' / 'field_results.csv'}

## Verification

Syntax, GET-only gate, real historical inventory parsing, and replay of the current empty-inventory responses passed. {historical_note} No fabricated responses were used. The workbook was not changed.

## Limitation and next action

AC transition is a possible explanation for the empty inventories, not a verified cause. This snapshot does not establish hardware failure or unsupported fields. Repeat one capture after the user confirms a stable powered-on window or AC completion; no automatic retry is scheduled.
'''
(p / 'SUMMARY.md').write_text(summary, encoding='utf-8')
(p.parent / '20261010_raid10i_redfish_progress.md').write_text(summary, encoding='utf-8')
files = [script, p / 'run_collection.py', p / 'SUMMARY.md',
         *(p / 'run_20261010_151118').glob('*.json'),
         *(p / 'verified_replay_20261010_151118').glob('*')]
manifest = [{'path': str(f.relative_to(p)), 'sha256': hashlib.sha256(f.read_bytes()).hexdigest()}
            for f in files if f.is_file()]
(p / 'evidence_sha256.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
print('PASS: syntax, GET-only gate, real inventory replay, and 10 pending field classifications.')
print('Summary and SHA-256 evidence manifest saved.')
