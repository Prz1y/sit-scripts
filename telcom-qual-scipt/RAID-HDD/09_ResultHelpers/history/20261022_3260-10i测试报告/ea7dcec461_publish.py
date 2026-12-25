from pathlib import Path
from zipfile import ZipFile
from lxml import etree as E
from datetime import datetime,timezone,timedelta
import json,hashlib,shutil
O=Path(__file__).parent;BASE=O.parent.parent.parent;r=json.loads((O/'revision.json').read_text(encoding='utf-8'));P=Path(r['source']);S=Path(r['staged']);sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(P)==r['before_sha256'],'concurrent edit';assert sha(Path(r['backup']))==r['before_sha256'];assert sha(S)==r['sha256']
with ZipFile(S) as z,ZipFile(r['backup']) as old:
 assert z.testzip() is None
 for n in z.namelist():
  if n!='word/document.xml':assert z.read(n)==old.read(n)
 ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'};root=E.fromstring(z.read('word/document.xml'));ts=[''.join(p.xpath('.//w:t/text()',namespaces=ns)) for p in root.xpath('//w:body/w:p',namespaces=ns)];text='\n'.join(ts)
 assert text.count('测试结果：PASS')==62 and text.count('测试结果：ongoing')==1
 assert '23.1 48H压力稳定性测试' in text and '版本 V1.3' in text
 assert len(root.xpath('//w:object',namespaces=ns))==22
shutil.copy2(S,P);assert sha(P)==r['sha256']
now=datetime.now(timezone(timedelta(hours=8))).strftime('%Y-%m-%d %H:%M:%S +08:00');r.update({'published_at':now,'visual':'passed','pages':27,'package_parts_unchanged':True,'verification':'passed'})
(O/'verification_published.json').write_text(json.dumps(r,ensure_ascii=False,indent=2),encoding='utf-8')
log=f'''\nHandoff snapshot {now}
1. Status block
[目标 Goal] 将第23项48H压力测试写入报告，标为ongoing；已完成。
[范围 Scope] 报告正文；62项PASS及22个成功附件保持不变；Excel及测试任务未操作。
[阶段 Phase] delivery
[基线 Baseline] ongoing来自本轮用户明确指令，recorded；开始时间2026-10-23 00:08:45 +08:00来自启动记录，recorded；未作当前进度测量。报告62 PASS+1 ongoing，measured；{now}；绑定文件版本；verified。
[产物 Artifacts] {P}；V1.3；27页；SHA256 {r['sha256']}；正文、版面和包部件核验通过。
[阻塞 Blocker] none。
[下一步 Next] 修订报告已交付；停止本次编辑。

Baseline ledger
Key | Value | Type | Source | Observation time | Validity | Verification status
第23项 状态 | ongoing | recorded | 本轮用户指令 | 观察时间未知，报告更新于{now} | 仅为报告记录，不是实机当前状态测量 | verified intent
第23项 开始及范围 | 2026-10-23 00:08:45 +08:00；四VD RAID0/1/5/10，计划48h，96点 | recorded | 23、压力测试/压力稳定性测试（覆盖不同的RAID级）/20261023_host176_4VD并发48h/执行记录.md | 启动记录日期2026-10-23 | 绑定该轮，进度需另行刷新 | recorded
报告 版本 | V1.3，62 PASS、1 ongoing、22包 | measured | {O/'verification_published.json'} | {now} | 文件变化失效 | verified

2. Artifact ledger
Ownership | Path | Version | Acceptance item | Evidence | Verification | Gap
报告 | {P} | V1.3 SHA256 {r['sha256']} | 第23项加入ongoing | {O/'revision.json'}；{O/'report.pdf'}；{O/'verification_published.json'} | 62 PASS及1 ongoing、27页视觉检查、除document.xml外所有包部件与修订前一致；{now} | none
可恢复副本 | {r['backup']} | SHA256 {r['before_sha256']} | 修订前内容保留 | 修订前报告 | 复制及写入前哈希一致 | none

3. Unresolved conflicts
none。ongoing为本次明确指定的报告状态，未改写Excel第57行、未提前判为PASS，未增加阶段性成功压缩包。

版本记录：V1.3 | 2026-10-23 | 补入23.1 48H压力稳定性测试，结果ongoing | 当前报告修改请求。
'''
with (BASE/'20261022_测试报告交付记录.md').open('a',encoding='utf-8') as f:f.write(log)
print('PUBLISHED',P,'VERSION V1.3','62 PASS + 1 ongoing','SHA256',r['sha256'])
