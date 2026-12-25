from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from xml.sax.saxutils import escape
import re,json
base=Path(r'D:\working2\9月\zcode work space\raid10i_rename_20261010')
src=base/'SAS卡RAID卡测试用例V1.0_20260624_before.xlsx'
out=base/'SAS卡RAID卡测试用例V1.0_20260624_patched.xlsx'
updates={'H5':'10i 双卡：2.3.1.24->2.7.0.22\n2026-09-05 download+restart\n证据：2、版本更新测试\n机器176_ps3cli.log','H58':'2轮500次完成 (176: JBOD + 10i-RAID VD), Fail=0; 台账见 [24、稳定性测试-通用自动化]\\README.txt','H59':'3轮500次完成 (85 JBOD, 176 10i-RAID VD, 85 18i-RAID VD), Fail=0; 台账见 [24、稳定性测试-通用自动化]\\README.txt'}
for r,f in zip(range(63,73),['Manufacturer','SerialNumber','Model','FirmwareVersion','RAIDName','ControllerName','Size','BBUModel','BBUHealth','Health']): updates[f'F{r}']=f'27、Redfish字段测试\\{f}'
def replace_cell(xml,addr,value):
 pat=re.compile(r'<c\b(?=[^>]*\br="'+re.escape(addr)+r'")[^>]*>.*?</c>')
 m=pat.search(xml)
 if not m: raise RuntimeError('cell not found: '+addr)
 opening=re.match(r'<c\b[^>]*>',m.group(0)).group(0)
 if re.search(r'\bt="[^"]+"',opening): opening=re.sub(r'\bt="[^"]+"','t="inlineStr"',opening)
 else: opening=opening[:-1]+' t="inlineStr">'
 body='<is><t xml:space="preserve">'+escape(value)+'</t></is>'
 return xml[:m.start()]+opening+body+'</c>'+xml[m.end():]
with ZipFile(src) as zin:
 blobs={i.filename:zin.read(i.filename) for i in zin.infolist()}
old=blobs['xl/worksheets/sheet1.xml'].decode('utf-8')
new=old
for a,v in updates.items(): new=replace_cell(new,a,v)
blobs['xl/worksheets/sheet1.xml']=new.encode('utf-8')
with ZipFile(out,'w',ZIP_DEFLATED) as z:
 for n,b in blobs.items(): z.writestr(n,b)
with ZipFile(out) as z:
 xml=z.read('xl/worksheets/sheet1.xml').decode('utf-8')
 assert all(escape(v) in xml for v in updates.values())
 assert all(z.read(n)==b for n,b in blobs.items() if n!='xl/worksheets/sheet1.xml')
report={'updated_cells':sorted(updates),'package_members_unchanged':len(blobs)-1,'only_sheet_xml_changed':True,'old_sheet_xml_bytes':len(old.encode()),'new_sheet_xml_bytes':len(new.encode()),'staged':str(out)}
(base/'regex_patch_validation.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(report,ensure_ascii=False))
