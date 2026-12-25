from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from lxml import etree as E
from copy import deepcopy
import json,re,hashlib
O=Path(__file__).parent;BASE=O.parent.parent;D=BASE/'交付';P=D/'MH221-5T_灵达3260-10i新固件测试报告_V1.0.docx';OUT=O/'delivery_staged'/P.name
W='http://schemas.openxmlformats.org/wordprocessingml/2006/main';RR='http://schemas.openxmlformats.org/officeDocument/2006/relationships';PK='http://schemas.openxmlformats.org/package/2006/relationships';NS={'w':W};q=lambda n:'{'+W+'}'+n
latest=json.loads((O/'workbook_current_20261023.json').read_text(encoding='utf-8'));rows=latest['rows'];bykey={f"{x['group']}.{x['sub']}":x for x in rows};packages=json.loads((O/'packages.json').read_text(encoding='utf-8'));pkg={x['project']:x for x in packages};perf=json.loads((O/'performance_verified.json').read_text(encoding='utf-8'));raid0=json.loads((O/'raid0_performance_verified.json').read_text(encoding='utf-8'))
with ZipFile(P) as z:parts={n:z.read(n) for n in z.namelist() if not n.startswith(('word/embeddings/','word/media/'))}
root=E.fromstring(parts['word/document.xml']);body=root.find(q('body'))
def text(p):return ''.join(p.xpath('.//w:t/text()',namespaces=NS))
def settext(p,s):
 rp=p.find('.//'+q('rPr'));rp=deepcopy(rp) if rp is not None else None
 for c in list(p):
  if c.tag!=q('pPr'):p.remove(c)
 r=E.SubElement(p,q('r'))
 if rp is not None:r.append(rp)
 for i,line in enumerate(s.splitlines()):
  if i:E.SubElement(r,q('br'))
  E.SubElement(r,q('t')).text=line
 return p
allp=list(body.findall(q('p')));h2=next(p for p in allp if text(p).startswith('12.1 '));res=next(p for p in allp if text(p)=='测试结果：PASS');expected=next(p for p in allp if text(p).startswith('预期结果：'));note=next(p for p in allp if text(p).startswith('测试说明：'));table_template=deepcopy(body.find(q('tbl')))
notes={
30:'2026-10-21至2026-10-22，完成槽位1 Online成员和槽位2 JBOD拔插验证。槽位1恢复成员并触发重建，SEL ID89留证；槽位2插回后自动恢复JBOD。2026-10-22 20:26核对：s0重建完成并Online，VD0 HOST85_R1恢复Optimal，双VD Optimal、8盘在位，SEL无新增告警。',
35:'2026-10-22，host176分别完成RAID1、RAID5、RAID10带IO重建。fio采用128K、randrw、读写比70:30、iodepth=16、direct=1、libaio，重建期间读写持续。各轮拔盘后对应VD降级，插回并恢复成员后完成重建，最终成员Online、VD Optimal；BMC、SEL及控制器事件相互印证。',
36:'2026-10-22，在BIOS Setup管理界面完成RAID1 10.000GB成员拔插及恢复。Virtual Drive 0由Optimal变为Degraded，替换缺失成员后恢复Optimal；现场照片和界面截图留证。',
52:f"2026-10-22，host176的12块WUH722424ALE604硬盘以JBOD直通运行24组参数。17:35:11–19:47:54完成，耗时2小时12分43秒；288/288个正式fio结果齐全，全部error=0，脚本退出码0。每组ramp_time=30s、runtime=300s，direct=1、libaio，硬盘写缓存Off，PCIe链路16 GT/s ×8。",
53:'2026-10-22，host176的12块WUH722424ALE604硬盘各建一个单成员RAID0，共12个VD，策略WT、nora、pdcache=off，物理盘写缓存Off。20:36:11–22:48:51完成，耗时2小时12分40秒；12盘×24组，288/288个正式fio结果齐全，全部error=0，脚本退出码0。每组ramp_time=30s、runtime=300s，direct=1、libaio，PCIe链路16 GT/s ×8。'}
def add_case(parent_before,x):
 key=f"{x['group']}.{x['sub']}";v=x['values'];name=v[2] or ''
 if x['group']==22:name='HDD '+str(v[3]).split('、',1)[-1]
 nodes=[settext(deepcopy(h2),key+' '+name),deepcopy(res),settext(deepcopy(expected),'预期结果：'+str(v[4])),settext(deepcopy(note),'测试说明：'+notes[x['row']])]
 for n in nodes:parent_before.addprevious(n)
 return nodes
def make_table(head,records,widths):
 t=deepcopy(table_template);trs=t.findall(q('tr'));hdr=deepcopy(trs[0]);tmpl=deepcopy(trs[1]);pr=t.find(q('tblPr'));grid=t.find(q('tblGrid'))
 for x in list(grid):grid.remove(x)
 for w in widths:E.SubElement(grid,q('gridCol')).set(q('w'),str(w))
 for tr in trs:t.remove(tr)
 for i,vals in enumerate([head]+records):
  tr=deepcopy(hdr if i==0 else tmpl);cells=tr.findall(q('tc'))
  while len(cells)<len(vals):tr.append(deepcopy(cells[-1]));cells=tr.findall(q('tc'))
  while len(cells)>len(vals):tr.remove(cells[-1]);cells=tr.findall(q('tc'))
  if i==0:
   tp=tr.find(q('trPr'))
   if tp is None:tp=E.SubElement(tr,q('trPr'))
   E.SubElement(tp,q('tblHeader'))
  for c,v,w in zip(cells,vals,widths):
   cp=c.find(q('tcPr'));cw=cp.find(q('tcW'));cw.set(q('w'),str(w));cw.set(q('type'),'dxa')
   oldp=c.find(q('p'));np=settext(deepcopy(oldp),str(v))
   pp=np.find(q('pPr'))
   if pp is None:pp=E.Element(q('pPr'));np.insert(0,pp)
   for a in list(pp):
    if a.tag in [q('keepNext'),q('spacing'),q('snapToGrid')]:pp.remove(a)
   E.SubElement(pp,q('snapToGrid')).set(q('val'),'0')
   sp=E.SubElement(pp,q('spacing'));sp.set(q('before'),'40');sp.set(q('after'),'40');sp.set(q('line'),'240');sp.set(q('lineRule'),'auto')
   if i<len(records):pp.insert(1 if pp.find(q('pStyle')) is not None else 0,E.Element(q('keepNext')))
   for z in list(c):
    if z.tag!=q('tcPr'):c.remove(z)
   c.append(np)
  t.append(tr)
 return t
current=None
for p in list(body):
 s=text(p);m=re.match(r'^(\d+\.\d+)\s+',s)
 if s=='27.10 Health':
  pp=p.find(q('pPr'))
  if pp is not None:
   for br in list(pp.findall(q('pageBreakBefore'))):pp.remove(br)
 if m and m.group(1) in bykey:current=bykey[m.group(1)]
 elif re.match(r'^\d+\s+',s) or s.startswith('附件 '):current=None
 if current and s.startswith('测试说明：') and current['row'] in notes:settext(p,'测试说明：'+notes[current['row']])
 if s.startswith('本报告依据'):settext(p,'本报告依据SAS卡RAID卡测试用例V1.0_20260624.xlsx编写，收录62项已通过的测试结果。各项按测试项目、预期结果、PASS结论、成功依据及原始附件组织，测试对象、参数、容量和覆盖范围与对应记录一致。')
 elif s.startswith('报告日期 '):settext(p,'报告日期 2026年10月23日    版本 V1.2')
anchor=next(p for p in body if text(p).startswith('附件 12_'))
add_case(anchor,next(x for x in rows if x['row']==35))
t=make_table(['RAID级别','VD容量','重建开始','重建完成','时长'],[['RAID1','32GB','10:55:12','12:30:39','95分27秒'],['RAID5','8GB','14:34:35','14:43:38','9分03秒'],['RAID10','8GB','15:33:01','15:39:08','6分07秒']],[1500,1300,2300,2300,2346]);caption=settext(deepcopy(note),'重建结果 2026年10月22日 时间为北京时间');pp=caption.find(q('pPr'))
if pp is None:pp=E.Element(q('pPr'));caption.insert(0,pp)
pp.insert(0,E.Element(q('pageBreakBefore')));anchor.addprevious(caption);anchor.addprevious(t)
add_case(anchor,next(x for x in rows if x['row']==36))
anchor=next(p for p in body if text(p).startswith('22.8 '));add_case(anchor,next(x for x in rows if x['row']==52))
sr=perf['seq_1m_MB_s']['read'];sw=perf['seq_1m_MB_s']['write']
t=make_table(['1MiB参数','单盘最低 MB/s','单盘平均 MB/s','单盘最高 MB/s','12盘合计 MB/s'],[['顺序读',f"{sr['min']:.2f}",f"{sr['mean']:.2f}",f"{sr['max']:.2f}",f"{sr['sum']:.2f}"],['顺序写',f"{sw['min']:.2f}",f"{sw['mean']:.2f}",f"{sw['max']:.2f}",f"{sw['sum']:.2f}"]],[1800,2100,2100,2100,1646]);anchor.addprevious(t)
add_case(anchor,next(x for x in rows if x['row']==53));sr=raid0['seq_1m_MB_s']['read'];sw=raid0['seq_1m_MB_s']['write']
t=make_table(['1MiB参数','单盘最低 MB/s','单盘平均 MB/s','单盘最高 MB/s','12盘合计 MB/s'],[['顺序读',f"{sr['min']:.2f}",f"{sr['mean']:.2f}",f"{sr['max']:.2f}",f"{sr['sum']:.2f}"],['顺序写',f"{sw['min']:.2f}",f"{sw['mean']:.2f}",f"{sw['max']:.2f}",f"{sw['sum']:.2f}"]],[1800,2100,2100,2100,1646]);anchor.addprevious(t)
# Replace each OLE paragraph with the new native Word Package object and bind new relationships.
rels=E.fromstring(parts['word/_rels/document.xml.rels'])
for rel in list(rels):
 if rel.get('Type','').endswith(('/image','/oleObject')):rels.remove(rel)
newparts={};oleparas=[]
with ZipFile(O/'attachments.docx') as z:
 ar=E.fromstring(z.read('word/_rels/document.xml.rels'));amap={r.get('Id'):r for r in ar};aroot=E.fromstring(z.read('word/document.xml'))
 for p in aroot.findall('.//'+q('body')+'/'+q('p')):
  if p.find('.//'+q('object')) is None:continue
  cp=deepcopy(p)
  for el in cp.iter():
   old=el.get('{'+RR+'}id')
   if not old:continue
   rr=amap[old];target=rr.get('Target');b=z.read('word/'+target);num=len(newparts)+1;rid='rIdResult'+str(num);tar=('embeddings/' if rr.get('Type').endswith('/oleObject') else 'media/')+'result'+str(num)+Path(target).suffix
   newparts['word/'+tar]=b;el.set('{'+RR+'}id',rid);newr=E.SubElement(rels,'{'+PK+'}Relationship');newr.set('Id',rid);newr.set('Type',rr.get('Type'));newr.set('Target',tar)
  oleparas.append(cp)
 types=E.fromstring(parts['[Content_Types].xml']);atypes=E.fromstring(z.read('[Content_Types].xml'))
 for el in atypes:
  if E.QName(el).localname=='Default' and not any(t.get('Extension')==el.get('Extension') for t in types):types.append(deepcopy(el))
pkgfiles=sorted((O/'delivery_staged/测试结果附件').glob('*.zip'));assert len(oleparas)==len(pkgfiles)==22;om={p.name:n for p,n in zip(pkgfiles,oleparas)}
lastpkg=None
for p in list(body):
 s=text(p)
 if s.startswith('附件 '):
  name=s.removeprefix('附件 ').strip();lastpkg=next(x for x in packages if x['package']==name)
 elif p.find('.//'+q('object')) is not None:
  assert lastpkg;np=deepcopy(om[lastpkg['package']]);p.addprevious(np);body.remove(p)
 elif s.startswith('附件内容：'):
  assert lastpkg;body.remove(p)
# Use plain author metadata, with no assistant/process attribution.
if 'docProps/core.xml' in parts:
 core=E.fromstring(parts['docProps/core.xml'])
 for el in core:
  if E.QName(el).localname in ['creator','lastModifiedBy']:el.text=''
 parts['docProps/core.xml']=E.tostring(core,xml_declaration=True,encoding='UTF-8',standalone=True)
parts['word/document.xml']=E.tostring(root,xml_declaration=True,encoding='UTF-8',standalone=True);parts['word/_rels/document.xml.rels']=E.tostring(rels,xml_declaration=True,encoding='UTF-8',standalone=True);parts['[Content_Types].xml']=E.tostring(types,xml_declaration=True,encoding='UTF-8',standalone=True)
full='\n'.join(text(p) for p in body);assert full.count('测试结果：PASS')==62
for w in ['用户口径','收敛','智能体','Codex','ZCode','OpenCode','主表判定','未填写','N/A']:assert w.lower() not in full.lower(),w
with ZipFile(OUT,'w',ZIP_DEFLATED,compresslevel=6) as z:
 for n,b in {**parts,**newparts}.items():z.writestr(n,b)
(O/'report_text.txt').write_text(full,encoding='utf-8');mapping=[{'row':x['row'],'key':f"{x['group']}.{x['sub']}",'name':x['values'][2] or x['values'][3],'result':x['values'][6]} for x in rows if x['values'][6]=='P'];(O/'report_mapping.json').write_text(json.dumps(mapping,ensure_ascii=False,indent=2),encoding='utf-8')
print('REPORT',OUT,'BYTES',OUT.stat().st_size,'CASES',len(mapping),'EMBEDDED',len(om))
