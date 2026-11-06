from pathlib import Path
import xml.etree.ElementTree as E,zipfile,json,re,hashlib
TASK=Path(__file__).parent;cfg=json.loads((TASK/'writeback_state.json').read_text('utf8'));edits=json.loads((TASK/'wb_edits.json').read_text('utf8'))
NS='http://schemas.openxmlformats.org/spreadsheetml/2006/main';N={'m':NS};E.register_namespace('',NS);part='xl/worksheets/sheet5.xml'
def tag(x):return '{'+NS+'}'+x
def read(z):
 ss=[''.join(x.itertext()) for x in E.fromstring(z.read('xl/sharedStrings.xml')).findall('m:si',N)] if 'xl/sharedStrings.xml' in z.namelist() else []
 out={}
 for c in E.fromstring(z.read(part)).findall('m:sheetData/m:row/m:c',N):
  v=c.find('m:v',N)
  out[c.get('r')]=ss[int(v.text)] if c.get('t')=='s' else ''.join(c.find('m:is',N).itertext()) if c.get('t')=='inlineStr' else v.text if v is not None else None
 return out
with zipfile.ZipFile(cfg['backup']) as src,zipfile.ZipFile(TASK/'candidate.xlsx') as authored:
 vals=read(authored);root=E.fromstring(src.read(part));data=root.find('m:sheetData',N);cells={c.get('r'):c for row in data for c in row}
 for a,v in edits.items():
  assert vals[a]==v,(a,v,vals[a]);r=re.search(r'\d+',a)[0];row=next(x for x in data if x.get('r')==r);row.attrib.pop('hidden',None)
  c=cells.get(a)
  if c is None:c=E.SubElement(row,tag('c'),{'r':a,'s':cells['H24' if a.startswith('H') else 'I24'].get('s','0')})
  for x in list(c):c.remove(x)
  c.set('t','inlineStr');E.SubElement(E.SubElement(c,tag('is')),tag('t')).text=v
 patched=E.tostring(root,encoding='utf-8',xml_declaration=True)
 with zipfile.ZipFile(cfg['input'],'w',zipfile.ZIP_DEFLATED) as out:
  for info in src.infolist():out.writestr(info,patched if info.filename==part else src.read(info.filename))
with zipfile.ZipFile(cfg['input']) as out,zipfile.ZipFile(cfg['backup']) as src:
 assert out.testzip() is None;after=read(out);before=read(src)
 assert all(after[a]==v for a,v in edits.items())
 assert all(after.get(a)==v for a,v in before.items() if a not in edits)
 assert all(out.read(n)==src.read(n) for n in src.namelist() if n!=part)
 print('SAVED AND VERIFIED',len(cfg['rows']),'case updates; preserved every unrelated cell and XLSX part.')
