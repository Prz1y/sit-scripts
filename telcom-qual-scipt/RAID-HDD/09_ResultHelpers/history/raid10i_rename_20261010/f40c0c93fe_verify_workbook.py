from pathlib import Path
from openpyxl import load_workbook
import json
root=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
old=Path(r'D:\working2\9月\zcode work space\raid10i_rename_20261010\SAS卡RAID卡测试用例V1.0_20260624_before.xlsx')
new=root/'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
a=load_workbook(old,data_only=False)['RAID卡测试用例']; b=load_workbook(new,data_only=False)['RAID卡测试用例']
allowed={f'F{r}' for r in range(63,73)}|{'H5','H58','H59'}
value_diff=[]; style_diff=[]
for row in range(1,max(a.max_row,b.max_row)+1):
 for col in range(1,max(a.max_column,b.max_column)+1):
  x=a.cell(row,col); y=b.cell(row,col); addr=x.coordinate
  if x.value!=y.value and addr not in allowed: value_diff.append((addr,x.value,y.value))
  if x.style_id!=y.style_id: style_diff.append((addr,x.style_id,y.style_id))
verdict_old=[a[f'G{r}'].value for r in range(58,61)]+[a[f'G{r}'].value for r in range(63,73)]
verdict_new=[b[f'G{r}'].value for r in range(58,61)]+[b[f'G{r}'].value for r in range(63,73)]
assert not value_diff,(value_diff[:10],len(value_diff))
assert not style_diff,(style_diff[:10],len(style_diff))
assert verdict_old==verdict_new, (verdict_old,verdict_new)
assert verdict_new==['P','P',None,'P','P','P','P','P','P','P','Pending','Pending','P']
print(json.dumps({'allowed_path_cells':sorted(allowed),'unexpected_value_changes':len(value_diff),'style_changes':len(style_diff),'status_cells_58_60_63_72_preserved':verdict_new},ensure_ascii=False))

