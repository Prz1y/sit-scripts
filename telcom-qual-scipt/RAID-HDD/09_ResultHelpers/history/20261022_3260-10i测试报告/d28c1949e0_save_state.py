from pathlib import Path
from datetime import datetime,timezone,timedelta
import json,hashlib
O=Path(__file__).parent;D=O.parent/'交付';v=json.loads((O/'verification.json').read_text(encoding='utf-8'));now=datetime.now(timezone(timedelta(hours=8))).strftime('%Y-%m-%d %H:%M:%S +08:00')
rows=[]
for p in [Path(v['report']),*sorted((D/'测试结果附件').glob('*.zip'))]:
 h=hashlib.sha256(p.read_bytes()).hexdigest();key='报告' if p.suffix=='.docx' else p.name.split('_')[0]
 rows.append(f'| {key} | {p} | SHA256 {h} | 指定用例及成功原始证明 V1.0 | 原始索引 {O / "evidence_ledger.json"}；解析核验 {O / "verification.json"} | ZIP CRC、SHA256、内嵌回提一致；{now}；DOCX另完成30页视觉检查 | none |')
block=f'''[目标 Goal] 新测试报告编制完成；71条用例逐行对应，22个成功证据包内嵌，排除智能体判定文件。
[范围 Scope] 指定旧DOCX、指定XLSX及10i对应证据；报告和22个结果包done；未执行远端测试，原始文件保持不变。
[阶段 Phase] delivery
[基线 Baseline] 主表P=58/F=0/NA=8/未填写=5；适用63条；measured；workbook.json及源表回读；{now}；文件快照；verified。RAID无关软件报错不计失败，recorded，来源本轮用户补充，观察时间未知，无自动过期，verified intent。
[产物 Artifacts] {v['report']}；V1.0；SHA256 {v['report_sha256']}；30页、71条、22个内嵌ZIP核验通过；完整账本如下。
[阻塞 Blocker] none；源表5条未填写及OS兼容性无独立附件已在报告说明，不影响报告编制交付。
[下一步 Next] 交付本报告；验收检查已完成，停止本次编制工作。'''
baseline=f'''| Key | Value | Type | Source | Observation time | Validity | Verification status |
| --- | --- | --- | --- | --- | --- | --- |
| 主表 行2至72 结果 | P58/F0/NA8/空白5 | measured | {O/'workbook.json'}；源XLSX回读 | {now} | 对应此文件快照；文件变化失效 | verified |
| 模板 55个部件 | 原部件哈希保持 | measured | {O/'reference_parts.json'} | {now} | 对应参考DOCX；文件变化失效 | verified |
| 证据 22包 | 19568个文件哈希及内嵌ZIP回提一致 | measured | {O/'evidence_ledger.json'}；{O/'verification.json'} | {now} | 对应交付版本；内容变化失效 | verified |
| 验收口径 RAID无关软件报错 | 不作为RAID卡失败项 | recorded | 本轮用户补充指令 | 观察时间未知，意图确认于本轮 | 仅本报告范围 | verified intent |
'''
text=f'''Handoff snapshot {now}
1. Status block
{block}

Baseline ledger
{baseline}
2. Artifact ledger
| Ownership | Path | Version | Acceptance item | Evidence | Verification | Gap |
| --- | --- | --- | --- | --- | --- | --- |
'''+ '\n'.join(rows)+f'''

3. Unresolved conflicts
none。历史无关软件报错按本轮用户确认的RAID相关口径处理。原始未填项目保持未填，不扩展为测试通过。

规则与索引：源用例为指定XLSX；只读保存源材料；按当前用户要求交付成功证明，排除AI判定文件。完整单文件来源/哈希见evidence_ledger.json，DOCX用例映射见report_mapping.json，预览见report_final.pdf及report_final_pages。
'''
out=O.parent/'20261022_测试报告交付记录.md'
with out.open('a',encoding='utf-8') as f:f.write(text+'\n')
assert v['report_sha256'] in out.read_text(encoding='utf-8')
print(now);print(out);print('ARTIFACTS',len(rows),'DELIVERY_BYTES',sum(p.stat().st_size for p in D.rglob('*') if p.is_file()))
