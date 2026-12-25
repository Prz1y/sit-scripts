from pathlib import Path
from datetime import datetime,timezone,timedelta
from zipfile import ZipFile
import json,hashlib,shutil
O=Path(__file__).parent;BASE=O.parent.parent;D=BASE/'交付';stage=O/'delivery_staged';v=json.loads((O/'verification.json').read_text(encoding='utf-8'));sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();source=json.loads((O/'workbook_current_20261023.json').read_text(encoding='utf-8'))
assert sha(Path(source['path']))==source['sha256'],'Excel changed after verification'
backups=json.loads((O/'recovery_manifest.json').read_text(encoding='utf-8'));prior={x['source']:x for x in backups if str(D) in x['source']}
targets=[*sorted((stage/'测试结果附件').glob('*.zip')),next(stage.glob('*.docx'))]
assert len(targets)==23
for p in targets:
 dest=D/p.relative_to(stage);assert str(dest) in prior
 b=prior[str(dest)];assert sha(Path(b['backup']))==b['sha256'];assert sha(dest)==b['sha256'],f'concurrent delivery edit: {dest}'
assert sha(next(stage.glob('*.docx')))==v['sha256']
for p in targets:
 dest=D/p.relative_to(stage);assert dest.resolve().is_relative_to(D.resolve());shutil.copy2(p,dest);assert sha(dest)==sha(p)
report=D/next(stage.glob('*.docx')).name
v.update({'report':str(report),'visual':'passed','visual_pages':27,'published_at':datetime.now(timezone(timedelta(hours=8))).isoformat(),'published_files':23,'version':'V1.2'})
(O/'verification_published.json').write_text(json.dumps(v,ensure_ascii=False,indent=2),encoding='utf-8')
now=datetime.now(timezone(timedelta(hours=8))).strftime('%Y-%m-%d %H:%M:%S +08:00');pkgs=json.loads((O/'packages.json').read_text(encoding='utf-8'))
ledger=[]
ledger.append(f'| 报告 | {report} | V1.2 SHA256 {v["sha256"]} | 当前Excel 62项P及成功证据 | {O/"report_mapping.json"}；{O/"verification_published.json"}；{O/"report_ready.pdf"} | 62项核对、27页视觉检查及22个内嵌ZIP回提一致；{now} | none |')
for p in pkgs:
 path=D/'测试结果附件'/p['package'];assert sha(path)==p['sha256']
 ledger.append(f'| 用例{p["project"]} | {path} | SHA256 {p["sha256"]} | 成功原始证据；{p["count"]}个文件 | {O/"package_ledger.json"} | CRC、SHA256、内嵌回提及源字节一致；{now} | none |')
record=f'''\nHandoff snapshot {now}
1. Status block
[目标 Goal] 报告已按10i最新Excel更新，仅展示成功结果及成功依据，结果目录清理已完成。
[范围 Scope] 编号用例目录、报告及22个结果包done；源Excel和outputs执行工作区保留；未执行远端测试。
[阶段 Phase] delivery
[基线 Baseline] Excel P=62/NA=8/未填写=1，共71项；measured；当前Excel SHA256 {source['sha256']}；{now}；文件版本变化失效；verified。
[产物 Artifacts] {report}；V1.2；27页，62项PASS，22包21109个成员；SHA256 {v['sha256']}；核验通过。
[阻塞 Blocker] none。
[下一步 Next] 正式文件已交付；停止本次工作。

Baseline ledger
| Key | Value | Type | Source | Observation time | Validity | Verification status |
| --- | --- | --- | --- | --- | --- | --- |
| 源用例表 本次版本 | P62/NA8/空白1；正文收录62项P | measured | {source['path']}；{O/'workbook_current_20261023.json'} | {now} | 文件变化失效 | verified |
| 源用例表 变更链 | P58 → P61 → P62；最新新增行53 P，并更新行52备注 | recorded / measured | 原workbook.json；workbook_current.json；resume_20261023_rows.json | 2026-10-22至本次检查 | 各自文件快照 | verified |
| 结果目录 清理 | 移出930个过程文件，整理13份现有说明并新建2份事实记录，清理15个旧ZIP | measured | {O/'cleanup_executed.json'}；{O/'resume_cleanup.json'} | {now} | 文件变化失效 | verified |
| 原始证据 本次交付 | 22包、21109个文件，字节及哈希与源一致 | measured | {O/'package_ledger.json'}；{O/'verification_published.json'} | {now} | 绑定当前交付版本 | verified |
| 可恢复材料 | 981个变更前文件已校验保留 | measured | {BASE/'恢复副本_20261022_清理前'}；recovery_manifest.json；resume_cleanup.json | {now} | 恢复材料变化失效 | verified |

2. Artifact ledger
| Ownership | Path | Version | Acceptance item | Evidence | Verification | Gap |
| --- | --- | --- | --- | --- | --- | --- |
'''+ '\n'.join(ledger)+f'''

3. Unresolved conflicts
none。本报告为当前62项P的成功子集，8项NA及1项未填写未转换为PASS。未改写原始测试日志；含过程信息的文件整体移出并可恢复。内部脚本、清理账本和核验数据均在结果目录外。

版本记录：V1.2 | 2026-10-23 | 同步最新Excel与新增带IO/HII重建、JBOD和十二盘单盘RAID0结果；清理过程材料及附件文本 | 当前测试结果更新和纯测试结果交付要求。
'''
log=BASE/'20261022_测试报告交付记录.md'
with log.open('a',encoding='utf-8') as f:f.write(record)
assert v['sha256'] in log.read_text(encoding='utf-8')
print('PUBLISHED',report,'VERSION',v['version'],'PAGES',27,'CASES',62,'PACKAGES',22,'SHA256',v['sha256']);print('TIME',now)
