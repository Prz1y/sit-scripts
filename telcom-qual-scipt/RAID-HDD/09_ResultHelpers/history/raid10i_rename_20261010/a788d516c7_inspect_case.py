from openpyxl import load_workbook
from pathlib import Path
p=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx')
s=load_workbook(p,data_only=True)['RAID卡测试用例']
big='';sub=''
for r in range(2,73):
 a,b,c,d=[s.cell(r,i).value for i in (1,2,3,4)]
 if a is not None:
  big=f'{a}、{b}';sub='';print('BIG',big)
 if c:
  sub=str(c).strip();print('  SUB',sub)
 if big.startswith('22、') and c is None and d:
  print('    MODE',str(d).splitlines()[0])
