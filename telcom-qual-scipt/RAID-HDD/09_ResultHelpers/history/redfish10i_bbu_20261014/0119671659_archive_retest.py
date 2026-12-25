import json, shutil, hashlib
from pathlib import Path
base=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\27、Redfish字段测试')
work=Path(r'D:\working2\9月\zcode work space')
source=work/'redfish10i_bbu_20261014'/'20261014_100631'
r=json.loads((source/'results.json').read_text(encoding='utf-8'))
index=json.loads((source/'index.json').read_text(encoding='utf-8'))
assert len(index)==4 and all(x.get('http')==200 for x in index)
assert len(r['results'])==2 and all(x['target_match'] for x in r['results'])
for entry in index:
    assert hashlib.sha256((source/entry['file']).read_bytes()).hexdigest()==entry['sha256']
for field in ['BBUModel','BBUHealth']:
    target=base/field/source.name
    target.mkdir(exist_ok=False)
    raw=target/'raw';raw.mkdir()
    for entry in index: shutil.copy2(source/entry['file'],raw/entry['file'])
    shutil.copy2(source/'index.json',target/'index.json')
    shutil.copy2(source/'results.json',target/'results.json')
    text='# '+field+' Redfish retest\n\nObserved: '+r['observed_at']+'\n\n'
    text+='Both 3260-10i 4G controllers: PASS for field availability using the existing OEM mapping.\n\n'
    if field=='BBUModel':
        text+='Exact CapacitanceName JSON string: "\\u0014BU-C01". The first character is U+0014, a control character. The visible suffix is BU-C01; no corrected model is inferred. This is a formatting anomaly and is not a clean model-string validation.\n'
    else:text+='CapacitanceStatus.Health="OK"; CapacitanceStatus.State="Enabled" on both controllers.\n'
    text+='\nPrevious State=Absent evidence is preserved. Four GET requests, all HTTP 200; system identity matched. Workbook was not changed.\n'
    (target/'RESULT.md').write_text(text,encoding='utf-8')
scripts=base/'脚本'
shutil.copy2(source.parent/'retest_bbu.py',scripts/'retest_bbu_20261014.py')
report='# RAID 3260-10i BBU Redfish retest - 2026-10-14\n\n'+r['observed_at']+'\n\nBBUHealth: PASS on both controllers, Health=OK, State=Enabled.\nBBUModel: PASS for populated field availability; exact value "\\u0014BU-C01" has a U+0014 leading control character. Model formatting anomaly is recorded without inferring a corrected value.\n\nFour read-only GETs, all HTTP 200; expected system identity matched; two 3260-10i 4G controllers, firmware 2.7.0.22. Raw SHA-256 verified against index.\n\nEvidence: '+str(source)+'\nPer-item evidence: '+str(base/'BBUModel'/source.name)+'\n'+str(base/'BBUHealth'/source.name)+'\n\nPrevious evidence preserved. Workbook unchanged. No configuration or power operation.\n'
(work/'20261014_raid10i_bbu_redfish_retest.md').write_text(report,encoding='utf-8')
print('ARCHIVE_VERIFIED; GET_HTTP_200=4; CONTROLLERS=2; RAW_SHA256=PASS; WORKBOOK=UNCHANGED')