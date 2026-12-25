from pathlib import Path
import re,json
root=Path.cwd();work=root/'outputs/20261021_host176_热备_Copyback_重建'
report='''# 测试完成情况与当前配置

更新时间：2026-10-21 17:58（Asia/Shanghai）。机器10.8.149.176，SN QMR805KC0006A。

| 项目 | 已完成范围 | 当前状态 |
| --- | --- | --- |
| bootdrive定序 | VD、JBOD各完成设置/查询/重启后的SG顺序验证 | PASS |
| Global Hot Spare | RAID1全局热备自动接管、重建约121秒，成员更新并恢复Optimal | 功能PASS；BMC web和独立降级SEL验收待补 |
| Copyback | RAID1替换盘插回原槽，自动回拷约120秒，成员Online、原热备恢复GHS | 功能PASS；BMC web及显示一致性验收待补 |
| 系统下无IO重建 | RAID1拔盘、换盘、自动重建约122秒，VD0恢复Optimal | 功能PASS；BMC web验收待补 |
| 系统下带IO重建 | 已完成fio读写、拔盘降级、插盘自动重建及过程采集 | 未完成最终验收；按用户清UG指令停止 |
| BIOS/HII下重建 | 尚未执行 | 待测 |
| 其他支持的冗余RAID级别重建 | 尚未覆盖 | 待测 |

灯态按用户最新要求跳过，不再作为后续待确认步骤，不添加新的现场灯态记录。未完成的BMC页面/SEL要求不以其他证据冒充完成。

## 当前配置

按用户要求已将该机器RAID卡下全部测试盘统一UGood：/c1/e65/s4–s15共12/12块，均无DG、无Foreign；/c0 VD=0、/c1 VD=0；BootDrive=No Boot Drive。fio及本轮观察采集均停止。独立系统盘/dev/sda、SN VDF25020800A002642和根文件系统保持正常。

测试临时策略已恢复原值：EmergencyUG=On，EmergencyGHS=On，MoveBack=On。

独立回读证据：clear_ug_verify_readback.txt、raw/clear_to_ug/final/。

历史成功测试记录描述的是各自完成时的状态；当前已无阵列，不得据历史记录声称当前RAID1仍存在。
'''
(work/'测试完成清单.md').write_text(report,encoding='utf-8')
p=root/'12、重建功能测试/系统下带IO重建功能测试/20261021_host176_RAID1/当前状态.md'
s=p.read_text(encoding='utf-8')
s=s.replace('状态：RUNNING，尚未最终验收。','状态：已按用户清UG指令停止，未完成最终验收，不判定PASS。')
s=re.sub(r'\n当前等待用户反馈65:13替换盘的重建灯态：.*?\n','\n',s)
s+='\n用户已要求跳过灯态，无需记录；随后要求全部阵列转UGood。17:55:41停止延长fio，17:58:16最终回读全部12盘UGood、零VD、无Foreign。保留本轮已有原始数据，不将未完成的带IO流程判定为PASS。\n'
p.write_text(s,encoding='utf-8')
for name in ['阶段记录.md','测试记录.md']:
 p=root/'12、重建功能测试/系统下重建功能测试/20261021_host176_RAID1'/name
 s=p.read_text(encoding='utf-8')
 s=s.replace('本轮已确认拔盘后故障灯亮；重建过程中灯的颜色、闪烁状态未获得现场确认，BMC web页面显示尚未验证。已完成的功能结果与这些待补项分开记录。','BMC web页面显示尚未验证。已完成的功能结果与待补项分开记录。')
 p.write_text(s,encoding='utf-8')
with (work/'当前阶段.md').open('a',encoding='utf-8') as f:f.write('\n17:58最终配置：用户要求跳过灯态且不用记录，并要求本机所有RAID转UG。已停止fio与观察进程、删除/c1全部5VD、所有12盘setgood、清理Foreign。独立验证/c0 VD0、/c1 VD0、12/12 UGood且DG-、无Foreign、No Boot Drive，OS/dev/sda正常。EmergencyUG/MoveBack已恢复On。带IO测试按用户换配置指令中止，未最终验收，不能列PASS。完成/剩余清单已存测试完成清单.md。后续未获新配置指令不得自行重建阵列。\n')
print('STATUS_AND_CHECKLIST_SAVED')
