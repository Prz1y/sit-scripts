from pathlib import Path
import zipfile,xml.etree.ElementTree as E,re,json,hashlib,os
work=Path(__file__).parent
path=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx')
backup=path.with_name(path.stem+'.bak.20261014_ExcelUpdate.xlsx')
assert hashlib.sha256(path.read_bytes()).digest()==hashlib.sha256(backup.read_bytes()).digest(),'Source changed during editing'
ns={'m':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
patch=json.loads((work/'patches.json').read_text(encoding='utf-8'));part='xl/worksheets/sheet1.xml'
def cell_text(c,ss):
 t=c.attrib.get('t');v=c.find('m:v',ns)
 if t=='inlineStr':return ''.join(c.find('m:is',ns).itertext())
 if t=='s':return ss[int(v.text)]
 return v.text if v is not None else ''
with zipfile.ZipFile(work/'authored.xlsx') as z:
 strings=[''.join(e.itertext()) for e in E.fromstring(z.read('xl/sharedStrings.xml')).findall('m:si',ns)] if 'xl/sharedStrings.xml' in z.namelist() else []
 tree=E.fromstring(z.read(part));authored={c.attrib['r']:cell_text(c,strings) for c in tree.findall('m:sheetData/m:row/m:c',ns)}
 for ref,text in patch.items():assert authored[ref]==text,(ref,authored.get(ref))
with zipfile.ZipFile(backup) as z:
 original=z.read(part).decode('utf-8');updated=original
 for ref,text in patch.items():
  head=r'<c\b(?=[^>]*\br="'+ref+r'")[^>]*?'
  pattern=head+r'/>|'+head+r'>[\s\S]*?</c>'
  matches=list(re.finditer(pattern,updated));assert len(matches)==1,ref
  m=matches[0];attrs=m.group().split('>',1)[0].removeprefix('<c').rstrip('/').strip()
  attrs=re.sub(r'\s+t="[^"]*"','',attrs)
  escaped=text.replace('&','&amp;').replace('<','&lt;').replace('>','&gt;')
  replacement='<c '+attrs+' t="inlineStr"><is><t xml:space="preserve">'+escaped+'</t></is></c>'
  updated=updated[:m.start()]+replacement+updated[m.end():]
 head=r'<c\b(?=[^>]*\br="(?:'+'|'.join(patch)+r')")[^>]*?'
 scrub=lambda s:re.sub(head+r'/>|'+head+r'>[\s\S]*?</c>','',s)
 assert scrub(original)==scrub(updated),'Unrelated worksheet XML changed'
 out=work/'publish.xlsx'
 with zipfile.ZipFile(out,'w') as targetzip:
  for info in z.infolist():targetzip.writestr(info,updated.encode('utf-8') if info.filename==part else z.read(info.filename))
with zipfile.ZipFile(backup) as sourcezip,zipfile.ZipFile(out) as targetzip:
 assert sourcezip.namelist()==targetzip.namelist()
 assert targetzip.testzip() is None
 for name in sourcezip.namelist():
  if name!=part:assert sourcezip.read(name)==targetzip.read(name),name
 final=E.fromstring(targetzip.read(part));cells={c.attrib['r']:c for c in final.findall('m:sheetData/m:row/m:c',ns)}
 for ref,value in patch.items():assert cell_text(cells[ref],[])==value,ref
os.replace(out,path)
(work/'verification.json').write_text(json.dumps({'changed_cells':patch,'backup':str(backup),'unrelated_xml_preserved':True,'all_other_zip_entries_identical':True,'zip_crc':'PASS'},ensure_ascii=False,indent=2),encoding='utf-8')
print('PUBLISHED_IN_PLACE; ONLY_TARGET_CELLS_CHANGED; UNRELATED_PARTS_BYTE_IDENTICAL; ZIP_CRC=PASS')
