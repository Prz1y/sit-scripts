# Apply item-8 rows 19/20/21 updates. Run when the workbook is closed in Excel/WPS.
# Backup: item10_round2_20261020\SAS卡RAID卡测试用例V1.0_20260624.bak.20261021_Rows19-21.xlsx
import openpyxl, sys
sys.stdout.reconfigure(encoding='utf-8')
src = r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx'
wb = openpyxl.load_workbook(src)
ws = wb['RAID卡测试用例']
assert ws.cell(19,3).value == 'BMC下删除RAID功能测试'
assert ws.cell(20,3).value == 'BMC下重建RAID功能测试'
assert ws.cell(21,3).value == 'BMC下硬盘定位功能、状态设置功能测试'
ws.cell(19,6).value = r'8、存储控制器带外管理功能测试\BMC下删除RAID功能测试\20261020_host85_OOB'
ws.cell(19,7).value = 'P'
ws.cell(19,8).value = ('带外删除结论：PASS，2026-10-20。\nDeleteVirtualDrive 删除既有 VD1 I10_RESERVED\n（RAID0,1023.750MB）data:0；控制器事件 DG 1 deleted、\n成员回 UGOOD；CLI/BMC 双侧确认消失。\n原参数重建恢复后 Optl。\nSEL 无删除类新增（删除记于控制器/事件日志页）。\n附记：CreateVirtualDrive 接口返回成功但未产生 VD，\n行18 结论（UI 实测）不变。')
ws.cell(20,6).value = r'8、存储控制器带外管理功能测试\BMC下重建RAID功能测试\20261020_host85_OOB'
ws.cell(20,7).value = 'P'
ws.cell(20,8).value = ('带外重建结论：PASS，2026-10-20。\n500GB RAID1 临时VD：带外离线→上线触发全量重建。\nSEL c9/ca = Rebuild In Progress Asserted/Deasserted；\n重建中 PD 显示 Rebuild、BMC 视图 rebuild_progress\n17→35→52→67→90→完成；完成后原生事件\nRebuild completed、VD 回 OPTIMAL、PD 回 Online。\n临时VD已删，现场恢复。')
ws.cell(21,6).value = r'8、存储控制器带外管理功能测试\BMC下硬盘定位功能、状态设置功能测试\20261020_host85_OOB'
ws.cell(21,7).value = 'P'
ws.cell(21,8).value = ('带外定位/状态设置结论：PASS，2026-10-20。\n状态设置：offline/online（成员盘，SEL cb/cc）、\nUG/JBOD（s2 经已确认前置流程，OOB state 0/64 生效）、\nHS（SetPhysicalManageHotSpare 全局热备）均双侧回读一致。\n定位：物理盘/逻辑盘/直通盘(JBOD态) start/stop 均 data:0，\nBMC led_status 1→0 回读。\n边界：GHS 直转 UG/JBOD 被拒 272630330（与CLI一致）；\n带外擦除与带外巡检 BMC Web 未提供对应功能（源码动作清单\n与页面可用操作佐证），如实记录。\n页面截图待补（BMC登录接口长时间不可用）。')
wb.save(src)
wb2 = openpyxl.load_workbook(src)
ws2 = wb2['RAID卡测试用例']
for r in (19,20,21):
    print(f'行{r}: G={ws2.cell(r,7).value} F={str(ws2.cell(r,6).value)[:40]}')
print('APPLIED_AND_VERIFIED')
