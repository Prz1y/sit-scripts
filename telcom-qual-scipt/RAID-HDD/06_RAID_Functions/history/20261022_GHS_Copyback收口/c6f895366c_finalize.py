from pathlib import Path
import hashlib,json
root=Path.cwd();e=root/'outputs/20261021_BMC网页补证'
(e/'SHA256SUMS.txt').write_text('\n'.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name for p in sorted(e.iterdir()) if p.is_file() and p.name!='SHA256SUMS.txt')+'\n',encoding='utf-8')
p=root/'outputs/20261021_host176_热备_Copyback_重建/当前阶段.md'
with p.open('a',encoding='utf-8') as f:f.write('\n2026-10-22最终口径纠正：用户明确BMC或RAID卡日志有降级事件即可替代独立降级SEL要求；已核实网页36316/36315、卡日志Seq0x76e63/0x76e62、Code163/407，GHS本轮RAID1收口P。用户确认BMC物理盘页面需重启OS刷新，因此Copyback先前未刷新旧状态不作为失败依据，按CLI+网页事件+SEL确认本轮RAID1收口P，刷新机制来源是用户确认，本次未重启机器。已更新两份报告、网页补证说明、完成清单和原Excel G32/H32/G33/H33；G32:G34最终P/P/P。原始日志及显示快照保留。最终原表SHA256=90912d54be61cc48cc94c8c1e9b40d288f4b72d08561312ea55175cb92b3c272。机器全UG最终配置本轮未变；带IO/HII/其他级别仍未完成，不能声称整个原始全级别任务已完成。\n')
print('CHECKPOINT_AND_EVIDENCE_HASHES_UPDATED')
