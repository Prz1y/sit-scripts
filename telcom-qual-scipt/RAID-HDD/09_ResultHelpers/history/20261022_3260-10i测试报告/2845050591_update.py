from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from lxml import etree as E
from copy import deepcopy
import hashlib,json,sys
from openpyxl import load_workbook
O=Path(__file__).parent; B=O.parent.parent; P=next((B/'交付').glob('*.docx'))
SRC=Path('D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i')
RUN=next((SRC/'23、压力测试').rglob('结果摘要.md')).parent
sha=lambda b:hashlib.sha256(b).hexdigest()
W='http://schemas.openxmlformats.org/wordprocessingml/2006/main'; R='http://schemas.openxmlformats.org/officeDocument/2006/relationships'; REL='http://schemas.openxmlformats.org/package/2006/relationships'
ns={'w':W,'r':R};q=lambda n:'{'+W+'}'+n
text=lambda p:''.join(p.xpath('.//w:t/text()',namespaces=ns))
def replace(p,s):
 rp=p.find('.//'+q('rPr'));rp=deepcopy(rp) if rp is not None else None
 for c in list(p):
  if c.tag!=q('pPr'):p.remove(c)
 r=E.SubElement(p,q('r'))
 if rp is not None:r.append(rp)
 E.SubElement(r,q('t')).text=s
 return p
if sys.argv[1]=='prepare':
 before=P.read_bytes(); backup=O/'修订前报告_V1.3.docx';assert not backup.exists();backup.write_bytes(before);assert sha(backup.read_bytes())==sha(before)
 book=SRC/'SAS卡RAID卡测试用例V1.0_20260624.xlsx';s=load_workbook(book,data_only=True).active
 assert s['G57'].value=='P';assert sum(s.cell(r,7).value=='P' for r in range(2,73))==63
 js=list((RUN/'json').glob('*.json'));assert len(js)==96
 assert all(j['error']==0 for p in js for j in json.loads(p.read_text())['jobs'])
 assert 'FORMAL_SCRIPT_EXIT_CODE=0' in (RUN/'运行记录/state.txt').read_text()
 files=[]
 for p in RUN.rglob('*'):
  if not p.is_file():continue
  rel=p.relative_to(RUN);k=rel.parts[0]
  if k in ('json','jobfile') or p.name in ('性能汇总_原始.csv','性能测试结果.xlsx') or (k=='公共配置及前后快照' and p.name not in ('smoke_stress.conf','launch_stress.sh','watch_stress.sh','worker_stress.sh','pd_after_smoke.txt','delete_vd.log','vd_cleared.txt','pd_unconfigured.txt','prep_summary.txt')) or (k=='运行记录' and p.name in ('formal.log','state.txt')):
   files.append(p)
 package=O/'23_48H压力稳定性测试_成功证据.zip'
 with ZipFile(package,'w',ZIP_DEFLATED) as z:
  for p in sorted(files):z.write(p,p.relative_to(RUN).as_posix())
 with ZipFile(package) as z:
  assert z.testzip() is None
  for p in files:assert sha(z.read(p.relative_to(RUN).as_posix()))==sha(p.read_bytes())
 rec={'source':str(P),'backup':str(backup),'before_sha256':sha(before),'excel':str(book),'excel_sha256':sha(book.read_bytes()),'package':str(package),'package_sha256':sha(package.read_bytes()),'members':len(files),'raw_json':96,'version':'V1.4'}
 (O/'revision.json').write_text(json.dumps(rec,ensure_ascii=False,indent=2),encoding='utf-8');print(json.dumps(rec,ensure_ascii=False))
else:
 rec=json.loads((O/'revision.json').read_text(encoding='utf-8'));assert sha(P.read_bytes())==rec['before_sha256']
 with ZipFile(P) as z:parts={n:z.read(n) for n in z.namelist()}
 root=E.fromstring(parts['word/document.xml']);body=root.find(q('body'));ps=list(body.findall(q('p')))
 start=next(i for i,p in enumerate(ps) if text(p).startswith('23.1 '));end=next(i for i,p in enumerate(ps) if text(p)=='24 稳定性测试')
 section=ps[start:end];assert len(section)==4
 replace(section[1],'测试结果：PASS')
 for c in section[1].findall('.//'+q('color')):c.set(q('val'),'008000')
 replace(section[2],'预期结果：连续进行48小时fio压力测试，系统正常运行，测试前后系统日志、BMC日志、SEL及SMART检查满足验收要求。')
 replace(section[3],'测试说明：host176（SN QMR805KC0006A），3260-10i /c1，RAID0/1/5/10四个VD、12盘并发。2026-10-23 00:08:45至10-25 00:09:06（北京时间），持续48小时00分21秒；24组×4VD，96/96点完成，fio error均为0，脚本退出码0。期间未重启，无新增存储相关系统日志报错及SEL事件；终态4VD均Optl、12盘Online。本项验收允许老盘65:15介质错误计数4446→4448，其余11盘计数不变，测试通过。')
 for p in ps:
  if text(p).startswith('报告日期 '):replace(p,'报告日期 2026年10月26日    版本 V1.4')
  elif text(p).startswith('本报告依据'):replace(p,'本报告依据SAS卡RAID卡测试用例V1.0_20260624.xlsx编写，收录63项PASS测试结果。用例表共71项，其中63项P、8项NA。各项按测试项目、预期结果、测试结果、测试说明及原始附件组织，测试对象、参数、容量和覆盖范围与对应记录一致。')
 with ZipFile(O/'attachment.docx') as z:
  ar=E.fromstring(z.read('word/document.xml'));obj=deepcopy(ar.xpath('//w:p[w:r/w:object]',namespaces=ns)[0]);rels=E.fromstring(z.read('word/_rels/document.xml.rels'))
  mainrels=E.fromstring(parts['word/_rels/document.xml.rels']);ids={r.get('Id') for r in mainrels};num=100
  for e in obj.iter():
   key='{'+R+'}id'
   if key not in e.attrib:continue
   old=e.get(key);rr=next(r for r in rels if r.get('Id')==old)
   while f'rId{num}' in ids:num+=1
   new=f'rId{num}';ids.add(new);num+=1;e.set(key,new)
   target=rr.get('Target');dest='embeddings/oleObject48h.bin' if 'embeddings/' in target else 'media/48h_'+Path(target).name
   parts['word/'+dest]=z.read('word/'+target)
   nr=E.SubElement(mainrels,'{'+REL+'}Relationship',Id=new,Type=rr.get('Type'),Target=dest)
 label=deepcopy(section[2]);replace(label,'附件 '+Path(rec['package']).name)
 for e in list(obj.iter()):
  if e.tag=='{urn:schemas-microsoft-com:vml}shapetype':e.getparent().remove(e)
  elif e.tag=='{urn:schemas-microsoft-com:vml}shape':e.set('style','width:64pt;height:46pt')
 section[-1].addnext(label);label.addnext(obj)
 parts['word/document.xml']=E.tostring(root,xml_declaration=True,encoding='UTF-8',standalone=True)
 parts['word/_rels/document.xml.rels']=E.tostring(mainrels,xml_declaration=True,encoding='UTF-8',standalone=True)
 out=O/P.name
 with ZipFile(out,'w',ZIP_DEFLATED) as z:
  for n,b in parts.items():z.writestr(n,b)
 with ZipFile(out) as z,ZipFile(rec['backup']) as old:
  assert z.testzip() is None
  for n in old.namelist():
   if n not in ('word/document.xml','word/_rels/document.xml.rels'):assert z.read(n)==old.read(n),n
  txt='\n'.join(text(p) for p in body);assert txt.count('测试结果：PASS')==63;assert 'ongoing' not in txt
  assert len(root.xpath('//w:object',namespaces=ns))==23
  assert E.tostring(root.find('.//'+q('tbl')))==E.tostring(E.fromstring(old.read('word/document.xml')).find('.//'+q('tbl')))
 sys.path.insert(0,str(O.parent));from cfb import extract_zip
 assert sha(extract_zip(parts['word/embeddings/oleObject48h.bin']))==rec['package_sha256']
 rec.update(staged=str(out),sha256=sha(out.read_bytes()),pass_count=63,embedded_packages=23)
 (O/'revision.json').write_text(json.dumps(rec,ensure_ascii=False,indent=2),encoding='utf-8');print(json.dumps(rec,ensure_ascii=False))
