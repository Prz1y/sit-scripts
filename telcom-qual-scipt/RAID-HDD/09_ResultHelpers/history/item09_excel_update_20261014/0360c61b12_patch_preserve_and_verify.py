import datetime,json,re,shutil,zipfile,xml.etree.ElementTree as E
from pathlib import Path
from xml.sax.saxutils import escape
work=Path(__file__).parent
original=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx')
expected=json.loads((work/'expected_changes.json').read_text(encoding='utf-8'))
ns={'s':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
def values(z):
 strings=[]
 if 'xl/sharedStrings.xml' in z.namelist():strings=[''.join(si.itertext()) for si in E.fromstring(z.read('xl/sharedStrings.xml')).findall('s:si',ns)]
 result={}
 for c in E.fromstring(z.read('xl/worksheets/sheet1.xml')).findall('.//s:c',ns):
  if c.get('r') not in expected:continue
  if c.get('t')=='s':value=strings[int(c.find('s:v',ns).text)]
  elif c.get('t')=='inlineStr':value=''.join(c.find('s:is',ns).itertext())
  else:value=c.find('s:v',ns).text if c.find('s:v',ns) is not None else ''
  result[c.get('r')]=value
 return result
with zipfile.ZipFile(work/'edited_cells.xlsx') as z:authored=values(z)
assert authored==expected
for address in ['F23','F24','F25','F26']:assert (original.parent/expected[address]).is_dir()
stamp=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d_%H%M%S')
backup=work/(original.stem+'.bak.'+stamp+'_Item09Update.xlsx')
shutil.copy2(original,backup)
patterns={a:r'<c\b[^>]*\br="'+a+r'"[^>]*?(?:/>|>.*?</c>)' for a in expected}
with zipfile.ZipFile(backup) as source:
 entries={i.filename:source.read(i.filename) for i in source.infolist()}
 before=entries['xl/worksheets/sheet1.xml'].decode('utf-8');after=before
 for a,value in authored.items():
  m=re.search(patterns[a],after,re.S);assert m,a
  opening=m.group(0).split('>',1)[0].rstrip('/')
  opening=re.sub(r'\s+t="[^"]*"','',opening)
  cell=opening+' t="inlineStr"><is><t xml:space="preserve">'+escape(value)+'</t></is></c>'
  after=after[:m.start()]+cell+after[m.end():]
 stage=work/'workbook_staged.xlsx'
 with zipfile.ZipFile(stage,'w') as z:
  for info in source.infolist():z.writestr(info,after.encode('utf-8') if info.filename=='xl/worksheets/sheet1.xml' else entries[info.filename])
def untouched(xml):
 for pattern in patterns.values():xml=re.sub(pattern,'',xml,flags=re.S)
 return xml
assert untouched(before)==untouched(after)
with zipfile.ZipFile(stage) as z:
 assert z.testzip() is None and values(z)==expected
 for name,data in entries.items():
  if name!='xl/worksheets/sheet1.xml':assert z.read(name)==data,name
shutil.copy2(stage,original)
with zipfile.ZipFile(original) as z:assert values(z)==expected
(work/'verified_update.json').write_text(json.dumps({'workbook':str(original),'backup':str(backup),'changed_cells':expected,'verification':'Only13 requested cells changed; all other worksheet XML and package entries preserved byte for byte. Original cell styles unchanged; G22 kept blank.'},ensure_ascii=False,indent=2),encoding='utf-8')
print('EXCEL_UPDATED;G23:G26=P;H22=SKIP_NOTE;F23:F26=VERIFIED_PATHS;OTHER_CONTENT_AND_FORMAT=UNCHANGED;BACKUP_SAVED')