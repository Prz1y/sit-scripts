import zipfile,xml.etree.ElementTree as E,json
from pathlib import Path
path=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx')
ns={'m':'http://schemas.openxmlformats.org/spreadsheetml/2006/main','r':'http://schemas.openxmlformats.org/officeDocument/2006/relationships'}
with zipfile.ZipFile(path) as z:
 ss=[]
 if 'xl/sharedStrings.xml' in z.namelist():
  ss=[''.join(i.itertext()) for i in E.fromstring(z.read('xl/sharedStrings.xml')).findall('m:si',ns)]
 book=E.fromstring(z.read('xl/workbook.xml'));rels=E.fromstring(z.read('xl/_rels/workbook.xml.rels'))
 mapping={r.attrib['Id']:r.attrib['Target'] for r in rels}
 for sheet in book.find('m:sheets',ns):
  print('SHEET',sheet.attrib['name']);target=mapping[sheet.attrib['{'+ns['r']+'}id']];part=target.lstrip('/') if target.startswith('/') else 'xl/'+target
  tree=E.fromstring(z.read(part));rows=[]
  for row in tree.findall('m:sheetData/m:row',ns):
   values={}
   for c in row.findall('m:c',ns):
    v=c.find('m:v',ns);t=c.attrib.get('t');text=(v.text or '') if v is not None else ''
    if t=='s':text=ss[int(text)] if text else ''
    elif t=='inlineStr':text=''.join(c.find('m:is',ns).itertext())
    if text:values[c.attrib['r']]=text
   rows.append({'row':int(row.attrib['r']),'values':values})
  if any(any('管理软件' in v or 'FW升降级' in v for v in row['values'].values()) for row in rows):
   print('PART',part)
   for row in rows:
    if row['row']<=35 or any(any(k in v for k in ['FW升降级','驱动卸载','管理软件','管理工具','信息检查','FW升级测试','FW降级测试']) for v in row['values'].values()):print(json.dumps(row,ensure_ascii=False))
   Path(__file__).with_name('sheet_inventory.json').write_text(json.dumps({'sheet':sheet.attrib['name'],'part':part,'rows':rows,'merges':[i.attrib['ref'] for i in tree.findall('m:mergeCells/m:mergeCell',ns)]},ensure_ascii=False,indent=2),encoding='utf-8')
 print('NATIVE_PARTS', [s for s in z.namelist() if any(k in s for k in ['drawing','vml','comment','pivot','external','embedding'])])