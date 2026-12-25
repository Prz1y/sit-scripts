import datetime,json,re,shutil,zipfile,xml.etree.ElementTree as E
from pathlib import Path
from xml.sax.saxutils import escape
base=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
work=Path(r'D:\working2\9月\zcode work space\redfish10i_bbu_20261014')
original=base/'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
ns={'s':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
addresses=['G70','H70','G71','H71']
def read_cells(z):
 shared=[]
 if 'xl/sharedStrings.xml' in z.namelist():
  shared=[''.join(si.itertext()) for si in E.fromstring(z.read('xl/sharedStrings.xml')).findall('s:si',ns)]
 root=E.fromstring(z.read('xl/worksheets/sheet1.xml'))
 result={}
 for c in root.findall('.//s:c',ns):
  if c.get('r') not in addresses:continue
  if c.get('t')=='s':value=shared[int(c.find('s:v',ns).text)]
  elif c.get('t')=='inlineStr':value=''.join(c.find('s:is',ns).itertext())
  else:value=c.find('s:v',ns).text
  result[c.get('r')]=value
 return result
with zipfile.ZipFile(work/'edited_cells.xlsx') as authored:
 values=read_cells(authored)
assert values['G70']==values['G71']=='P'
stamp=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d_%H%M%S')
backup=original.with_name(original.stem+'.bak.'+stamp+'_BBUUpdate.xlsx')
shutil.copy2(original,backup)
with zipfile.ZipFile(backup) as source:
 entries={i.filename:source.read(i.filename) for i in source.infolist()}
 sheet=entries['xl/worksheets/sheet1.xml'].decode('utf-8')
 patched=sheet
 for address,value in values.items():
  pattern=r'<c\b[^>]*\br="'+address+r'"[^>]*>.*?</c>'
  match=re.search(pattern,patched,re.S);assert match
  tag=match.group(0).split('>',1)[0]
  tag=re.sub(r'\s+t="[^"]*"','',tag)
  replacement=tag+' t="inlineStr"><is><t xml:space="preserve">'+escape(value)+'</t></is></c>'
  patched=patched[:match.start()]+replacement+patched[match.end():]
 stage=work/'workbook_patch_staged.xlsx'
 with zipfile.ZipFile(stage,'w') as output:
  for info in source.infolist():
   output.writestr(info,patched.encode('utf-8') if info.filename=='xl/worksheets/sheet1.xml' else entries[info.filename])
with zipfile.ZipFile(stage) as verified:
 assert read_cells(verified)==values
 for name,raw in entries.items():
  if name!='xl/worksheets/sheet1.xml':assert verified.read(name)==raw,name
 def exclude_targets(xml):
  for address in addresses:xml=re.sub(r'<c\b[^>]*\br="'+address+r'"[^>]*>.*?</c>','',xml,flags=re.S)
  return xml
 assert exclude_targets(sheet)==exclude_targets(verified.read('xl/worksheets/sheet1.xml').decode('utf-8'))
shutil.copy2(stage,original)
with zipfile.ZipFile(original) as final:assert read_cells(final)==values
record={'workbook':str(original),'backup':str(backup),'changed_cells':values,'verification':'Only G70,H70,G71,H71 changed; all other package entries and worksheet XML outside those cells preserved byte for byte.'}
(work/'workbook_update_verified.json').write_text(json.dumps(record,ensure_ascii=False,indent=2),encoding='utf-8')
print('VERIFIED: G70/G71=P; H70/H71=updated; all other content preserved; backup='+backup.name)