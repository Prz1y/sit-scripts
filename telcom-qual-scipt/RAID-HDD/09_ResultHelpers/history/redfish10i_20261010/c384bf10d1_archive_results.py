"""Archive the captured run by test-case major item and field subitem."""
import ast
import csv
import hashlib
import json
from pathlib import Path
import shutil

task = Path(__file__).parent
source = task / 'classified_20261010_151439'
live = task / 'run_20261010_151439'
major = Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\27、redfish 功能测试')
run_id = '20261010_151439'
common = major / '_运行记录' / run_id
common.mkdir(parents=True, exist_ok=False)
raw = common / 'raw'
scripts = common / '脚本'
raw.mkdir()
scripts.mkdir()
index = json.loads((source / 'index.json').read_text(encoding='utf-8'))
report = json.loads((source / 'results.json').read_text(encoding='utf-8'))
assert report['matched_10i_cards'] == 2
assert report['counts'] == {'PASS': 10, 'NOT_APPLICABLE_NO_VOLUME': 2,
                            'PENDING_MAPPING': 4, 'PENDING_HARDWARE_ABSENT': 4}
assert len(index) == 11 and all(x['http'] == 200 and x['method'] == 'GET' for x in index)
for entry in index:
    assert (source / entry['file']).read_bytes() == (live / entry['file']).read_bytes()
    shutil.copy2(source / entry['file'], raw / entry['file'])
for name in ['index.json', 'results.json', 'field_results.csv']:
    shutil.copy2(source / name, common / name)
for name in ['collect_raid_redfish.py', 'run_collection.py']:
    text = (task / name).read_text(encoding='utf-8-sig')
    ast.parse(text)
    shutil.copy2(task / name, scripts / name)
fields = list(dict.fromkeys(row['field'] for row in report['results']))
summary_rows = []
for field in fields:
    rows = [row for row in report['results'] if row['field'] == field]
    verdict = 'PASS' if all(row['status'] in ['PASS', 'NOT_APPLICABLE_NO_VOLUME'] for row in rows) else 'PENDING'
    sub = major / field / run_id
    sub.mkdir(parents=True, exist_ok=False)
    (sub / 'result.json').write_text(json.dumps({'field': field, 'verdict': verdict, 'controllers': rows}, ensure_ascii=False, indent=2), encoding='utf-8')
    uris = {e['uri'] for row in rows for e in row['direct'] + row['alternatives']}
    # Always retain each controller and the shared inventory as context for missing/absent values.
    uris.update(['/redfish/v1/Systems/1/Oem/Chinatelecom/Inventory/RAID',
                 '/redfish/v1/Systems/1/Storages/RAIDStorage0',
                 '/redfish/v1/Systems/1/Storages/RAIDStorage1'])
    evidence_dir = sub / 'raw'
    evidence_dir.mkdir()
    for entry in index:
        if entry['uri'] in uris:
            shutil.copy2(raw / entry['file'], evidence_dir / entry['file'])
    text = [f'# {field}', '', f'Run: {run_id} (Asia/Shanghai)', f'Verdict: {verdict}', '',
            '| Controller | Status | Reason |', '|---|---|---|']
    for row in rows:
        text.append(f"| {row['controller']} | {row['status']} | {row.get('reason', '')} |")
    text += ['', 'Exact JSON paths and values are in result.json. Raw response copies are in raw/.',
             'Shared request index and executed script copies: ../../_运行记录/' + run_id,
             'PASS denotes populated field availability, not independent verification of physical inventory.']
    (sub / 'README.md').write_text('\n'.join(text) + '\n', encoding='utf-8')
    summary_rows.append((field, verdict, '; '.join(row['controller'] + '=' + row['status'] for row in rows)))
summary = ['# RAID 3260-10i Redfish field test', '',
           'Run: 2026-10-10 15:14:39 Asia/Shanghai. Overall: PENDING.',
           'Target identity matched the expected 10i system; two 3260-10i cards and four logical volumes were returned.',
           'All 11 collection requests returned HTTP 200. Only GET was used; no power/configuration/test-process operation was performed.', '',
           '| Case subitem | Verdict | Per-controller classification |', '|---|---|---|']
summary += [f'| {f} | {v} | {s} |' for f, v, s in summary_rows]
summary += ['', '## Interpretation', '',
            '- Manufacturer, SerialNumber, Model, FirmwareVersion, and Health have populated exact fields on both cards.',
            '- ControllerName has candidate StorageControllers[].Name; RAIDName and Size have volume Name and CapacityBytes. These semantic mappings remain pending confirmation rather than automatic PASS.',
            '- RAIDStorage0 has no logical volumes. RAIDName/Size are not applicable to that controller; RAIDStorage1 has four volumes and is evaluated separately.',
            '- Both cards return CapacitanceName="", CapacitanceStatus.Health=null, State="Absent". BBUModel/BBUHealth remain pending hardware coverage, not interface failure.',
            '- No hardware fault is established by this field test. No workbook result was changed.', '',
            '## File organization', '',
            'Major item: 27、redfish 功能测试. Each of the ten field subitems has its own dated run directory, result.json, README.md, and raw responses.',
            'This directory holds the complete response set, request index, field CSV/JSON, and the final collector/runner scripts under 脚本/.', '',
            '## Reproduction', '',
            'The collector reads REDFISH_USER and REDFISH_PASSWORD from the environment. The runner uses the existing 10i launcher configuration, with no hardcoded credential in the archived scripts.',
            'Offline replay requires no credentials and no network. Run the archived collector with --host <BMC> --expected-serial <system serial> --output <new directory> --replay <this directory>. raw files must first be copied beside index.json for replay, or replay the original capture directory.', '',
            '## Remaining evidence', '',
            'Confirm the accepted standard-field mapping for ControllerName/RAIDName/Size. Verify BBUModel/BBUHealth with the required capacitance hardware present; no hardware operation was attempted.']
(common / 'SUMMARY.md').write_text('\n'.join(summary) + '\n', encoding='utf-8')
progress = f'''# RAID 3260-10i Redfish progress - 2026-10-10 15:14

The user requested a fresh capture and evidence organization by major/subitem, including scripts. Capture completed: two cards, four volumes, 11 GET responses, all HTTP 200. Overall PENDING: five field subitems PASS, three mapping subitems PENDING, two BBU subitems PENDING because hardware is absent. No workbook result changed.

Archive: {major}
Full record: {common / 'SUMMARY.md'}
Source capture: {live}
The previous 15:11 empty-inventory snapshot remains preserved. Current observed inventories are populated; this does not establish the cause of the earlier empty snapshot.
'''
(task.parent / '20261010_raid10i_redfish_151439_progress.md').write_text(progress, encoding='utf-8')
files = [f for f in common.rglob('*') if f.is_file()]
for field in fields:
    files += [f for f in (major / field / run_id).rglob('*') if f.is_file()]
manifest = [{'path': str(f.relative_to(major)), 'size': f.stat().st_size,
             'sha256': hashlib.sha256(f.read_bytes()).hexdigest()} for f in files]
(common / 'sha256_manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')
for entry in manifest:
    assert hashlib.sha256((major / entry['path']).read_bytes()).hexdigest() == entry['sha256']
assert len(summary_rows) == 10 and sum(x[1] == 'PASS' for x in summary_rows) == 5
print('Archive verified:', str(major))
print('Subitems: 10; PASS: 5; PENDING: 5; copied files:', len(files))
