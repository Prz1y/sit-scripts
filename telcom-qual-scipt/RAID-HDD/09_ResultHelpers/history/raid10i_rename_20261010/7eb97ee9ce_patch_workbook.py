from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from xml.etree import ElementTree as ET
import shutil, json
src=Path(r'D:\working2\9月\zcode work space\raid10i_rename_20261010\SAS卡RAID卡测试用例V1.0_20260624_before.xlsx')
out=Path(r'D:\working2\9月\zcode work space\raid10i_rename_20261010\SAS卡RAID卡测试用例V1.0_20260624_patched.xlsx')
ns={'m':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
updates={
'H5':'10i 双卡：2.3.1.24->2.7.0.22\n2026-09-05 download+restart\n证据：2、版本更新测试\n机器176_ps3cli.log',
'H58':'2轮500次完成 (176: JBOD + 10i-RAID VD), Fail=0; 台账见 [24、稳定性测试-通用自动化]\\README.txt',
'H59':'3轮500次完成 (85 JBOD, 176 10i-RAID VD, 85 18i-RAID VD), Fail=0; 台账见 [24、稳定性测试-通用自动化]\\README.txt',
}
# H60 contains no path reference; retain exact value and verdict.
for r,field in zip(range(63,73),['Manufacturer','SerialNumber','Model','FirmwareVersion','RAIDName','ControllerName','Size','BBUModel','BBUHealth','Health']):
    updates[f'F{r}']=f'27、Redfish字段测试\\{field}'
with ZipFile(src,'r') as zin:
    members={i.filename:zin.read(i.filename) for i in zin.infolist()}
root=ET.fromstring(members['xl/worksheets/sheet1.xml'])
for addr,value in updates.items():
    cell=root.find(f".//m:c[@r='{addr}']",ns)
    if cell is None: raise RuntimeError(f'missing cell {addr}')
    cell.attrib['t']='inlineStr'
    for ch in list(cell):
        if ch.tag.endswith('}v') or ch.tag.endswith('}is'): cell.remove(ch)
    inline=ET.SubElement(cell,'{'+ns['m']+'}is')
    t=ET.SubElement(inline,'{'+ns['m']+'}t')
    if value.startswith(' ') or value.endswith(' ') or '\n' in value: t.set('{http://www.w3.org/XML/1998/namespace}space','preserve')
    t.text=value
members['xl/worksheets/sheet1.xml']=ET.tostring(root,encoding='utf-8',xml_declaration=True)
with ZipFile(out,'w',ZIP_DEFLATED) as zout:
    for name,data in members.items(): zout.writestr(name,data)
# Validate intended values and that all other uncompressed package members are byte-identical.
with ZipFile(out,'r') as z:
    check=ET.fromstring(z.read('xl/worksheets/sheet1.xml'))
    got={a:''.join(check.find(f".//m:c[@r='{a}']/m:is/m:t",ns).itertext()) for a in updates}
    assert got==updates,(got,updates)
    unchanged=[n for n,b in members.items() if n!='xl/worksheets/sheet1.xml' and z.read(n)!=b]
    assert not unchanged,unchanged
report={'updated_cells':sorted(updates),'unchanged_package_members':len(members)-1,'modified_package_member':'xl/worksheets/sheet1.xml','other_members_byte_identical':True,'staged':str(out)}
Path(out.with_suffix('.validation.json')).write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(report,ensure_ascii=False))
