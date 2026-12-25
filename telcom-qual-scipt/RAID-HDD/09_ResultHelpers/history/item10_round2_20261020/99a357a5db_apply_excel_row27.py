# Apply item-10 row 27 update to the RAID case workbook.
# Ready to run once the workbook is closed in Excel/WPS.
# Backup already taken: item10_round2_20261020\SAS卡RAID卡测试用例V1.0_20260624.bak.20261020_Item10Update.xlsx
import openpyxl, sys
sys.stdout.reconfigure(encoding='utf-8')
src = r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx'
wb = openpyxl.load_workbook(src)
ws = wb['RAID卡测试用例']
assert ws.cell(27,3).value == 'OS下命令模拟掉盘及恢复', ws.cell(27,3).value
assert ws.cell(27,7).value in (None, ''), 'row 27 result cell not empty: %r' % ws.cell(27,7).value
ws.cell(27,6).value = r'10、模拟掉盘及恢复功能测试\OS下命令模拟掉盘及恢复\20261020_host85_OS'
ws.cell(27,7).value = 'P'
ws.cell(27,8).value = ('OS命令结论：PASS，2026-10-20。\n'
 '7块成员盘逐一offline/online：RAID1降级Dgrd、RAID0成员离线VD Offline，\n'
 '均5秒内回Optl；SEL成对0x95-0xa2（槽位N=BPDISK(9+N)）。\n'
 'UG/JBOD/GHS状态offline/online均被拒20100246，状态不变、无SEL，s2已复原GHS。\n'
 'BMC Web存储页本轮>10min未渲染，页面截图待补；同机同操作BMC截图见项9 20261020复测。\n'
 '夹具与基线diff=0，/c3不变。物理指示灯观察待现场。')
wb.save(src)
wb2 = openpyxl.load_workbook(src)
ws2 = wb2['RAID卡测试用例']
print('F27=', repr(ws2.cell(27,6).value))
print('G27=', repr(ws2.cell(27,7).value))
print('H27 head=', repr(ws2.cell(27,8).value)[:80])
print('APPLIED_AND_VERIFIED')
