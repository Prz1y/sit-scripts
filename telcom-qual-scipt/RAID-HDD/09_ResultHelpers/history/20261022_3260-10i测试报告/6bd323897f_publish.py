from pathlib import Path
from zipfile import ZipFile
from lxml import etree as E
from datetime import datetime,timezone,timedelta
from copy import deepcopy
import hashlib,json,shutil,sys
O=Path(__file__).parent;B=O.parent.parent;r=json.loads((O/'revision.json').read_text(encoding='utf-8'));sha=lambda b:hashlib.sha256(b).hexdigest()
P=Path(r['source']);out=Path(r['staged']);assert sha(P.read_bytes())==r['before_sha256'];assert sha(Path(r['backup']).read_bytes())==r['before_sha256'];assert sha(out.read_bytes())==r['sha256'];assert sha(Path(r['excel']).read_bytes())==r['excel_sha256']
pack=B/'交付/测试结果附件'/Path(r['package']).name;assert not pack.exists()
with ZipFile(out) as z,ZipFile(r['backup']) as old:
 assert z.testzip() is None
 for n in old.namelist():
  if n not in ('word/document.xml','word/_rels/document.xml.rels'):assert z.read(n)==old.read(n),n
 ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'};q=lambda s:'{'+ns['w']+'}'+s;txt=lambda p:''.join(p.xpath('.//w:t/text()',namespaces=ns))
 a=E.fromstring(old.read('word/document.xml')).find(q('body'));b=E.fromstring(z.read('word/document.xml')).find(q('body'))
 def unchanged(body):
  nodes=[];skip=False
  for e in body:
   t=txt(e)
   if t=='23 压力测试':skip=True
   if t=='24 稳定性测试':skip=False
   if skip or t.startswith(('报告日期 ','本报告依据')):continue
   nodes.append(E.tostring(e))
  return nodes
 assert unchanged(a)==unchanged(b),'existing user content changed'
 assert sum(txt(e)=='测试结果：PASS' for e in b)==63
 sys.path.insert(0,str(O.parent));from cfb import extract_zip
 assert sha(extract_zip(z.read('word/embeddings/oleObject48h.bin')))==r['package_sha256']
shutil.copy2(r['package'],pack);assert sha(pack.read_bytes())==r['package_sha256']
shutil.copy2(out,P);assert sha(P.read_bytes())==r['sha256']
with ZipFile(P) as z:assert z.testzip() is None
r.update(published=str(P),delivered_package=str(pack),visual_pages=28,verification='63 PASS; 23 embedded packages; original body outside date/intro/section23 byte-identical; original 22 attachments byte-identical; Excel unchanged; ZIP CRC/source hashes/embedded payload verified',time=datetime.now(timezone(timedelta(hours=8))).isoformat())
(O/'verification_published.json').write_text(json.dumps(r,ensure_ascii=False,indent=2),encoding='utf-8')
ledger=B/'20261022_测试报告交付记录.md'
with ledger.open('a',encoding='utf-8') as f:
 f.write(f'''\n\nHandoff snapshot {r['time']}\n1. Status block\n[目标 Goal] 最终报告按最新主表更新，保留既有修改及原始证据。\n[范围 Scope] 报告第23项、日期、版本、汇总及48H附件；完成。Excel只读。\n[阶段 Phase] delivery\n[基线 Baseline] 主表63P/8NA，G57=P；原始96JSON error均0；48h00m21s，退出码0；2026-10-26本地回读已核验。验收例外来自主表H57：65:15 Media +2可接受，未声明计数未增加。\n[产物 Artifacts] {P}；V1.4；SHA256 {r['sha256']}；28页及23个嵌入附件已核验。\n[阻塞 Blocker] none\n[下一步 Next] 已交付，停止本次编辑。\n2. Artifact ledger\n报告/第23项 | {P} | V1.4 / {r['sha256']} | 63PASS及原修改保留 | 原始 {Path(r['excel']).parent/'23、压力测试'}；核验 {O/'verification_published.json'} | 正文保留比对、CRC、内嵌回读、28页图像核验通过，{r['time']} | none\n48H附件/20261023正式运行 | {pack} | {r['package_sha256']} | 96点及48H原始证据 | 227文件；结果摘要、执行说明、判定、冒烟过程文件未收入 | CRC、源文件及嵌入内容SHA256通过，{r['time']} | none\n恢复副本 | {r['backup']} | {r['before_sha256']} | 保留修订前报告 | 原文件 | SHA256一致，{r['time']} | none\n3. Unresolved conflicts\nnone；验收例外以已更新主表G57/H57为来源，不改写原始日志或磁盘计数。\n''')
print(json.dumps({'report':str(P),'sha256':r['sha256'],'pass':63,'NA':8,'packages':23,'members48h':227,'pages':28,'previous_edits':'preserved'},ensure_ascii=False))
