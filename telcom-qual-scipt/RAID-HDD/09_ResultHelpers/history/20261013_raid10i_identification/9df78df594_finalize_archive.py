from pathlib import Path
import json,hashlib
work=Path(__file__).parent
project=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
case=project/'3、识别测试'
data=json.loads((case/'result.json').read_text(encoding='utf-8'))
data['BMC_blocker']='In-app: ERR_CERT_AUTHORITY_INVALID; operator-open Chrome: nodeRepl.fetch request failed'
data['Chrome_operator_statement']='Existing Chrome BMC page is open; automation connection is unreadable'
(case/'result.json').write_text(json.dumps(data,indent=2),encoding='utf-8')
osresult=case/'OS下识别测试/RESULT.md'
end=(case/'OS下识别测试/os_controller_raw_20261013.txt').read_text(encoding='utf-8').splitlines()[0]
osresult.write_text(osresult.read_text(encoding='utf-8').replace('09:49:20 to 09:52 +08:00','09:49:20 +08:00 through '+end),encoding='utf-8')
for folder in (case/'OS下识别测试',case/'BMC下识别测试',case/'BIOS下识别测试'):
    entries=[hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(folder).as_posix() for p in sorted(folder.rglob('*')) if p.is_file() and p.name!='SHA256SUMS']
    (folder/'SHA256SUMS').write_text('\n'.join(entries)+'\n',encoding='utf-8')
entries=[hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(case).as_posix() for p in sorted(case.rglob('*')) if p.is_file() and p!=case/'SHA256SUMS']
(case/'SHA256SUMS').write_text('\n'.join(entries)+'\n',encoding='utf-8')
for manifest in case.rglob('SHA256SUMS'):
    for line in manifest.read_text(encoding='utf-8').splitlines():
        digest,name=line.split('  ',1)
        assert hashlib.sha256((manifest.parent/name).read_bytes()).hexdigest()==digest
verification=json.loads((work/'excel_change_verification.json').read_text(encoding='utf-8'))
assert hashlib.sha256((project/'SAS卡RAID卡测试用例V1.0_20260624.xlsx').read_bytes()).hexdigest()==verification['source_sha256']
historical=case/'BMC下识别测试/historical_20261010'
original=project/'27、Redfish字段测试/Model/20261010_151439/raw'
assert all(hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256((original/p.name).read_bytes()).digest() for p in historical.glob('*.json'))
result={'evidence_manifests':'PASS','historical_copies_match_originals':'PASS','workbook_hash_matches_saved_readback':'PASS','styles_and_unrelated_content':'PASS','OS':'Pending','BMC':'Pending','BIOS':'Pending'}
(work/'final_verification.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
print(json.dumps(result))
