# Apply item-10 row 31 (带外模拟掉盘及恢复) update.
# Run when the workbook is closed in Excel/WPS.
# Backup: item10_round2_20261020\SAS卡RAID卡测试用例V1.0_20260624.bak.20261020_Item10Row31.xlsx
import openpyxl, sys
sys.stdout.reconfigure(encoding='utf-8')
src = r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx'
wb = openpyxl.load_workbook(src)
ws = wb['RAID卡测试用例']
assert ws.cell(31,3).value == '带外模拟掉盘及恢复', ws.cell(31,3).value
assert ws.cell(31,7).value in (None, ''), 'row 31 result cell not empty: %r' % ws.cell(31,7).value
ws.cell(31,6).value = r'10、模拟掉盘及恢复功能测试\带外模拟掉盘及恢复\20261020_host85_OOB'
ws.cell(31,7).value = 'P'
ws.cell(31,8).value = ('带外结论：PASS，2026-10-20。BMC Web 存储页"切换物理磁盘状态"：\n'
 '7块成员盘带外离线/上线均生效（RAID1降级/最佳化、RAID0 VD Offline/回Optl），\n'
 'SEL成对 a3/a4、a5/a6、a9、b7/b8 及 s5/s6/s7 各一对；真实页面截图留证。\n'
 's2(GHS) 带外下线被拒 0x20100246，与 CLI 一致，状态不变。\n'
 '边界：RAID0 末盘带外上线后 VD 未自动回 Optl，in-band online force 收口；\n'
 'BMC Web 会话约20分钟超时、页面偶发卡慢，s5 后半程经同一接口提交。\n'
 '现场已恢复：8盘+双VD Optl+GHS，diff=0，/c3 不变。')
wb.save(src)
wb2 = openpyxl.load_workbook(src)
ws2 = wb2['RAID卡测试用例']
print('F31=', repr(ws2.cell(31,6).value))
print('G31=', repr(ws2.cell(31,7).value))
print('APPLIED_AND_VERIFIED')
