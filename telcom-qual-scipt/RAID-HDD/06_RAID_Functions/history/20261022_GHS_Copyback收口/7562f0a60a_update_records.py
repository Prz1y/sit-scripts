from pathlib import Path
import re,shutil,json
root=Path.cwd();w=root/'outputs/20261022_GHS_Copyback收口';backup=w/'记录更新前备份';backup.mkdir(exist_ok=True)
ghs=root/'11、Global Hot Spare&Copyback功能测试/Global Hot Spare功能测试/20261021_host176_RAID1/测试记录.md'
cb=root/'11、Global Hot Spare&Copyback功能测试/Copyback功能测试/20261021_host176_RAID1/测试记录.md'
for i,p in enumerate([ghs,cb]):shutil.copy2(p,backup/(str(i)+'_'+p.name))
s=ghs.read_text(encoding='utf-8')
s=re.sub(r'^状态：.*$', '状态：**PASS，限定2026-10-21成功的RAID1轮次**。2026-10-22用户确认可用BMC日志或RAID卡日志替代降级SEL要求。',s,flags=re.M)
s=s.replace('独立命名的RAID降级SEL仍未发现，功能PASS，完整验收Pending。','独立命名的RAID降级SEL仍未发现；按用户确认，以BMC控制器网页和RAID卡日志中的明确降级事件替代，限定本轮RAID1验收PASS。')
s+='''\n## 降级日志替代验收（2026-10-22）\n\n用户确认：若BMC日志或RAID卡日志包含降级记录，可作为替代证据。核对原始证据：\n\n- BMC存储控制器网页36316，2026/10/21 08:17:53，Code163：`VD/DG 0/0 is now DEGRADED`。\n- 网页36315，同一时间，Code407：`State change on VD/DG 0/0 from OPTIMAL(2) to DEGRADED(4)`。\n- RAID卡原始日志Controller Id1、SeqNum0x00076e63、Code163记录同一降级事件；SeqNum0x00076e62、Code407记录状态转换。\n- 网页36317及卡日志Code350记录热备自动重建；36324/36322及SEL160/161记录完成链。\n\n因此降级证据要求按确认口径满足，本轮GHS整体为PASS。保留SEL未单独命名降级的事实，不把控制器事件伪称SEL。证据见outputs/20261021_BMC网页补证/GHS_自动重建开始.png及outputs/20261021_host176_热备_Copyback_重建/raw/ghs/final/events.txt。\n'''
ghs.write_text(s,encoding='utf-8')
s=cb.read_text(encoding='utf-8')
s=re.sub(r'^结论：.*$','结论：**PASS，限定2026-10-21成功的RAID1轮次**。CLI、BMC网页历史事件及系统日志确认自动回拷成功。',s,flags=re.M)
start=s.index('## BMC及限制');end=s.index('本项不含灯态验收',start)
s=s[:start]+'''## BMC状态刷新机制\n\n用户于2026-10-22确认：BMC物理盘页面需要重启OS后刷新状态。因此回拷后未刷新的物理盘详情不作为实时状态验收依据。本轮按CLI实时回读、BMC控制器网页历史事件和SEL相互印证：替换盘Online，原热备恢复GHS，Moveback自动开始并完成，插盘及重建起止记录齐全。先前物理盘详情显示差异按此刷新机制说明，不再保留为Pending。说明来源为用户确认，原始JSON保留。\n\n'''+s[end:]
s=s.replace('回拷及热备恢复历史网页证据齐全；既有物理盘状态显示差异未重现闭环，完整验收Pending。','回拷及热备恢复历史网页证据齐全；按用户确认的页面刷新机制，未刷新的物理盘旧状态不阻塞本轮验收，限定本轮RAID1判定PASS。')
cb.write_text(s,encoding='utf-8')
p=root/'outputs/20261021_BMC网页补证/网页补证说明.md';shutil.copy2(p,backup/'网页补证说明.md');s=p.read_text(encoding='utf-8')
s=s.replace('独立RAID降级SEL未发现，整项仍Pending','用户确认允许BMC/卡日志替代降级SEL，明确降级事件已核实，RAID1 PASS')
s=s.replace('既有物理盘Status.Absent/Critical显示差异尚未闭环，整项仍Pending','用户确认物理盘详情需OS重启后刷新，按CLI及网页历史日志验收，RAID1 PASS')
s=s.replace('GHS的独立降级SEL、Copyback物理盘显示差异均明确保留。','2026-10-22用户确认BMC/卡日志可替代降级SEL，且BMC物理盘页面需重启OS刷新；据此两项限定RAID1验收PASS，原始日志保持原样。')
p.write_text(s,encoding='utf-8')
p=root/'outputs/20261021_host176_热备_Copyback_重建/测试完成清单.md';s=p.read_text(encoding='utf-8');s=s.replace('功能PASS，网页历史证据已补；独立降级SEL仍待核实','PASS，限定本轮RAID1；降级以已核实的BMC/卡日志替代').replace('功能PASS，网页历史证据已补；物理盘显示差异仍待核实','PASS，限定本轮RAID1；按已确认的物理盘页面刷新机制验收');p.write_text(s,encoding='utf-8')
for p in [ghs,cb]:
 text=p.read_text(encoding='utf-8');assert '验收Pending' not in text and '整项仍Pending' not in text
print('GHS_AND_COPYBACK_RAID1_RECORDS_UPDATED_TO_PASS')
