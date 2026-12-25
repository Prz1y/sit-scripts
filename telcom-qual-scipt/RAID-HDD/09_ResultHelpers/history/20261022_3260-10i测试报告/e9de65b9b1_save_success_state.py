from pathlib import Path
from datetime import datetime,timezone,timedelta
import json,hashlib
O=Path(__file__).parent;r=json.loads((O/'success_only_verification.json').read_text(encoding='utf-8'));now=datetime.now(timezone(timedelta(hours=8))).strftime('%Y-%m-%d %H:%M:%S +08:00')
r['visual_verified']=True;r['visual_verified_at']=now
(O/'success_only_verification.json').write_text(json.dumps(r,ensure_ascii=False,indent=2),encoding='utf-8')
record=f'''\nHandoff snapshot {now}
1. Status block
[目标 Goal] 根据最新指令，将报告修订为只展示PASS及成功依据；已完成全文修订和验证。
[范围 Scope] 当前报告正文done；58项PASS及22个成功证据附件done；源测试材料保留。
[阶段 Phase] delivery
[基线 Baseline] 报告58项PASS、26页、22个内嵌ZIP；measured；success_only_verification.json及Word预览；{now}；对应本次文件快照；verified。
[产物 Artifacts] {r['report']}；正文版本V1.1；SHA256 {r['sha256']}；58项正文及22个附件核验通过，26页视觉检查通过。
[阻塞 Blocker] none。
[下一步 Next] 交付修订报告；验收完成，停止本次修订。

Baseline ledger
Key | Value | Type | Source | Observation time | Validity | Verification status
报告 本次正文 | 58项已通过内容及成功依据，历史失败和异常描述已移除 | measured | {O/'success_only_verification.json'} | {now} | 文件内容变化失效 | verified
用户 最新筛选要求 | 整个报告仅保留成功及成功依据 | recorded | 当前用户消息 | 观察时间未知；本轮收到 | 仅本报告范围 | verified intent
源表 已知完整集 | 71项，P58/NA8/未填5；本修订只交付58项PASS子集 | recorded | 既有工作簿核验和本轮success_only_mapping.json | 原表核验2026-10-22 13:59 +08:00 | 历史文件快照，不延长动态有效期 | recorded

2. Artifact ledger
Ownership | Path | Version | Acceptance item | Evidence | Verification | Gap
报告 | {r['report']} | V1.1 SHA256 {r['sha256']} | 用户最新成功内容筛选要求 | {O/'success_only_mapping.json'}；{O/'success_only_verification.json'}；{O/'success_only_final.pdf'} | 58项PASS、正文关键词检查、26页视觉检查；{now} | none
成功证据附件 | {Path(r['report']).parent/'测试结果附件'} | 沿用前次22包哈希，逐包记录见前一快照 | 保留成功原始证据，不附智能体判定文件 | {O/'evidence_ledger.json'}；{O/'success_only_verification.json'} | 22包内嵌回提与外部ZIP逐字节一致；{now} | none
修订前可恢复副本 | {r['backup']} | SHA256 {r['backup_sha256']} | 原版本保留 | 修订前报告 | 复制前后哈希一致 | none

3. Unresolved conflicts
none。报告为用户明确要求的58项成功子集，未将原表其他项目转换成PASS。保留原始证据正文。当前权威修订脚本为revise_success_only.py及finalize_success_layout.py；早期build_report.py不包含本轮筛选，不应单独重建交付文件。
'''
p=O.parent/'20261022_测试报告交付记录.md'
with p.open('a',encoding='utf-8') as f:f.write(record)
assert r['sha256'] in p.read_text(encoding='utf-8')
print(now);print('SAVED',p)
