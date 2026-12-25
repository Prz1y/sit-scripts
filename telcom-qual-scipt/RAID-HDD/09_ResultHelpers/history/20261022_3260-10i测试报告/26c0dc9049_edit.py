from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from lxml import etree as E
from copy import deepcopy
from datetime import datetime,timezone,timedelta
import json,hashlib,shutil
O=Path(__file__).parent;BASE=O.parent.parent.parent;P=BASE/'交付/MH221-5T_灵达3260-10i新固件测试报告_V1.0.docx';sha=lambda b:hashlib.sha256(b).hexdigest()
before=P.read_bytes();backup=O/'修订前报告_V1.2.docx';assert not backup.exists();backup.write_bytes(before);assert sha(backup.read_bytes())==sha(before)
with ZipFile(P) as z:parts={n:z.read(n) for n in z.namelist()}
W='http://schemas.openxmlformats.org/wordprocessingml/2006/main';NS={'w':W};q=lambda s:'{'+W+'}'+s
root=E.fromstring(parts['word/document.xml']);body=root.find(q('body'));text=lambda p:''.join(p.xpath('.//w:t/text()',namespaces=NS))
def replace(p,s):
 rp=p.find('.//'+q('rPr'));rp=deepcopy(rp) if rp is not None else None
 for c in list(p):
  if c.tag!=q('pPr'):p.remove(c)
 r=E.SubElement(p,q('r'))
 if rp is not None:r.append(rp)
 for i,line in enumerate(s.splitlines()):
  if i:E.SubElement(r,q('br'))
  E.SubElement(r,q('t')).text=line
 return p
ps=list(body.findall(q('p')));assert not any(text(p).startswith('23 ') for p in ps)
h1=next(p for p in ps if text(p)=='24 稳定性测试');h2=next(p for p in ps if text(p).startswith('24.1 '));res=next(p for p in ps if text(p)=='测试结果：PASS');expect=next(p for p in ps if text(p).startswith('预期结果：'));note=next(p for p in ps if text(p).startswith('测试说明：'))
status=replace(deepcopy(res),'测试结果：ongoing')
for c in status.findall('.//'+q('color')):c.set(q('val'),'B26A00')
nodes=[replace(deepcopy(h1),'23 压力测试'),replace(deepcopy(h2),'23.1 48H压力稳定性测试'),status,
 replace(deepcopy(expect),'预期结果：连续进行48小时fio压力测试，系统正常运行，测试前后系统日志、BMC日志、SEL及SMART检查通过。'),
 replace(deepcopy(note),'测试说明：host176，系统SN QMR805KC0006A，3260-10i /c1。RAID0、RAID1、RAID5、RAID10四个VD并发，覆盖12块硬盘；24组模型，每组ramp_time=30s、runtime=7170s，计划持续48小时，共96个结果点。正式测试开始时间为2026-10-23 00:08:45 +08:00。本项状态为ongoing。')]
for p in nodes:h1.addprevious(p)
for p in ps:
 s=text(p)
 if s.startswith('本报告依据'):replace(p,'本报告依据SAS卡RAID卡测试用例V1.0_20260624.xlsx编写，收录62项PASS及1项ongoing测试。各项按测试项目、预期结果、测试结果、测试说明及原始附件组织，测试对象、参数、容量和覆盖范围与对应记录一致。')
 elif s.startswith('报告日期 '):replace(p,'报告日期 2026年10月23日    版本 V1.3')
alltext='\n'.join(text(p) for p in body);assert alltext.count('测试结果：PASS')==62 and alltext.count('测试结果：ongoing')==1
parts['word/document.xml']=E.tostring(root,xml_declaration=True,encoding='UTF-8',standalone=True)
staged=O/P.name
with ZipFile(staged,'w',ZIP_DEFLATED,compresslevel=6) as z:
 for n,b in parts.items():z.writestr(n,b)
with ZipFile(staged) as z,ZipFile(backup) as old:
 assert z.testzip() is None
 for n in old.namelist():
  if n!='word/document.xml':assert z.read(n)==old.read(n),n
record={'source':str(P),'backup':str(backup),'before_sha256':sha(before),'staged':str(staged),'sha256':sha(staged.read_bytes()),'version':'V1.3','pass':62,'ongoing':1,'embedded_packages':22,'time':datetime.now(timezone(timedelta(hours=8))).isoformat()}
(O/'revision.json').write_text(json.dumps(record,ensure_ascii=False,indent=2),encoding='utf-8');print(json.dumps(record,ensure_ascii=False))
