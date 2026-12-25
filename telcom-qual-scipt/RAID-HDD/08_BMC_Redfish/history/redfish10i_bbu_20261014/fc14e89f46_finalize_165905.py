"""Validate and file the two requested BBU retest results."""
import hashlib
import json
import shutil
from pathlib import Path

source = Path(__file__).parent / '20261014_165905'
project = Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\27、Redfish字段测试')
result = json.loads((source / 'results.json').read_text(encoding='utf-8'))
index = json.loads((source / 'index.json').read_text(encoding='utf-8'))
assert result['identity_match'] and len(result['results']) == 2
assert len(index) == 4
for request in index:
    assert request['http'] == 200
    assert hashlib.sha256((source / request['file']).read_bytes()).hexdigest() == request['sha256']
for row in result['results']:
    assert row['target_match'] and row['BBUModel'] == row['BBUHealth'] == 'PASS'
    assert row['CapacitanceName'] == 'BBU-C01'
    assert not any(ord(char) < 32 or ord(char) == 127 for char in row['CapacitanceName'])
    assert row['CapacitanceStatus'] == {'Health': 'OK', 'State': 'Enabled'}

for field, description, value, criterion in [
    ('BBUModel', '电池型号', 'BBU-C01', 'Oem.Public.CapacitanceName 为非空字符串；本次另核对不存在控制字符。'),
    ('BBUHealth', '电池状态', 'OK', 'Oem.Public.CapacitanceStatus.Health 为非空字符串，State 不为 Absent；本次 Health=OK、State=Enabled。'),
]:
    destination = project / field / source.name
    (destination / 'raw').mkdir(parents=True, exist_ok=False)
    for request in index:
        shutil.copy2(source / request['file'], destination / 'raw' / request['file'])
    for filename in ['results.json', 'index.json']:
        shutil.copy2(source / filename, destination / filename)
    lines = [f'# {field}（{description}）复测记录', '', f'复测时间：{result["observed_at"]}', '',
             '目标主机：10.8.149.176；通过对应 BMC Redfish 只读查询。系统序列号 QMR805KC0006A，身份匹配。', '',
             '结论：两张 3260-10i 4G 控制器均 PASS（P）。', '', f'判定标准：{criterion}', '',
             '| 控制器资源 | 型号 | 固件版本 | 字段值 | 电池状态 | 结论 |', '| --- | --- | --- | --- | --- | --- |']
    for row in result['results']:
        lines.append(f'| {row["card"]} | {row["CardModel"]} | {row["FirmwareVersion"]} | {value} | Enabled | PASS |')
    lines += ['', '本次 BBUModel 原始值为 "BBU-C01"，无 U+0014 或其他控制字符。', '',
              '采集复用脚本：`../../脚本/retest_bbu_20261014.py`。共 4 个 GET，均 HTTP 200；未修改设备配置。', '',
              '原始响应保存在 raw/，请求 URI、时间和 SHA-256 见 index.json，解析结果见 results.json。', '',
              '依据用户要求，仅保留本次结果，旧结果直接删除，不做备份。测试工作簿未修改。', '']
    (destination / 'RESULT.md').write_text('\n'.join(lines), encoding='utf-8')
    for request in index:
        assert hashlib.sha256((destination / 'raw' / request['file']).read_bytes()).hexdigest() == request['sha256']
    print(f'{field}: PASS; raw hashes verified; {destination}')
