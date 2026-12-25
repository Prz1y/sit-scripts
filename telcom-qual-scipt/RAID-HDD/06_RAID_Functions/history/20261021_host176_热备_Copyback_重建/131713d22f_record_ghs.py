from pathlib import Path
import json,re
root=Path.cwd(); work=root/'outputs/20261021_host176_热备_Copyback_重建'
case=root/'11、Global Hot Spare&Copyback功能测试/Global Hot Spare功能测试/20261021_host176_RAID1'
case.mkdir(parents=True,exist_ok=True)
s=(work/'raw/ghs/final/events.txt').read_text(); sel=(work/'raw/ghs/final/sel.txt').read_text()
assert 'Rebuild automatically started on PD 16(e65/s13)' in s
assert 'Rebuild completed on VD/DG 0/0' in s
assert 'Rebuild In Progress | Deasserted' in sel
report='''# 全局热备 RAID1 阶段测试记录

2026-10-21，10.8.149.176，SN QMR805KC0006A；/c1，PCI 0000:41:00.1，卡SN P02010060AS14347。

状态：**热备自动接管与重建功能 PASS；完整用例验收 PENDING**。尚缺 BMC web 实际显示证据；未发现独立命名的 RAID 降级 SEL，降级由控制器事件、CLI、Redfish 明确证实。不能用控制器事件替代该项 SEL 验收。

## 实测过程

1. 删除65:13（69HV9T8F）对应的单盘RAID0 VD9，执行 `ps3cli /c1 /e65 /s13 add hotsparedrive`，返回 Success。CLI为GHS，Type=Global Hot Spare、Revertible=Yes；BMC Redfish为HotspareType=Global、FirmwareStatus=HOT_SPARE。
2. 被测RAID1为VD0、32.000 GB、NAA 22a5000155f71d1a，原成员65:4（69HV71RF）和65:5（66JP3XUL）。用户确认65:4定位灯为“蓝色 开关旁边”。关闭定位灯后，用户拔出目标盘，反馈“不亮”“拔掉了 在外面”。本项无灯态验收，不以此判定PASS/FAIL。
3. 16:17:48，SEL记录BPDISK3_Status Drive Present Deasserted，控制器记录PD23(e65/s4) removed、VD0 DEGRADED。65:4从CLI和BMC当前盘清单消失。
4. 16:17:54，热备65:13自动进入Rebuild，控制器原文 `Rebuild automatically started on PD 16(e65/s13)`。未执行手动start rebuild。SEL a0为BPDISK12_Status Rebuild In Progress Asserted。
5. 重建进度连续采集，控制器记录16%、33%、49%、66%、83%、99%；BMC Redfish采到71%、VolumeState=Degraded、BackgroundTasks=Rebuild in progress，目标SN 69HV9T8F FirmwareStatus=Rebuild。
6. 16:19:55，SEL a1为Rebuild In Progress Deasserted。控制器记录Rebuild completed on PD16及VD0，VD0恢复OPTIMAL。重建起止约121秒。
7. 16:20:08回读：VD0 Optimal，成员65:13和65:5均Online；原65:4仍不在位；NAA保持一致。自动断言PASS。

## 证据及边界

原始证据位于 `outputs/20261021_host176_热备_Copyback_重建/`：

- prepare_ghs.txt、ready_pull.txt、before_pull.txt：热备配置、目标定位、拔盘前门禁。start locate成功，show locate不受CLI支持，未将帮助输出作为定位状态回读。
- after_pull.txt、verify_ghs.txt：重建中及完成回读。
- raw/ghs/observe/：PID8152的只读采集，5秒采样；状态变化时记录SEL及控制器事件，约1小时上限。
- raw/ghs/final/：完成后的VD/PD、SEL、控制器事件。
- bmc_ghs/、bmc_during_rebuild/、bmc_ghs_complete/：BMC Redfish原始资源。拔盘后BMC HDDPlaneDisk编号会重排，始终按SN和成员链接核对，不能按资源编号推断固定物理槽位。

浏览器桥读取现有Chrome BMC页两次超时；内置浏览器打开BMC报ERR_CERT_AUTHORITY_INVALID，未绕过证书提示。Redfish已获取，网页显示待补。

仅覆盖RAID1本轮全局热备，不代表所有RAID级别及后续Copyback/OS重建/HII重建已通过。

## 下一阶段

原65:4保持空槽，原盘在外。已删除65:12对应的单盘RAID0 VD8，将65:12（66J94GML，WWN5000CCA2FAE05722）释放为UGood，作为Copyback替换盘；已点亮其定位灯，等待用户确认位置，再移入原65:4空槽。本步骤尚未执行物理移动。
'''
(case/'测试记录.md').write_text(report,encoding='utf-8')
with (work/'当前阶段.md').open('a',encoding='utf-8') as f:
 f.write('\n16:20更新：GHS自动接管和重建功能验证通过，原盘65:4已拔出；VD0现为65:13+65:5，Optimal。完整用例仍缺BMC网页及独立RAID降级SEL。Copyback替换盘65:12/66J94GML已释放为UGood并点亮定位灯，原VD8已删除。下一步等用户确认替换盘物理位置，不能先移动或继续配置。\n')
print('STAGE_RECORD_SAVED')
