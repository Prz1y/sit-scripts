from pathlib import Path
from openpyxl import load_workbook
import json,re,datetime
base=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
out=Path(r'D:\working2\9月\zcode work space\raid10i_rename_20261010')
s=load_workbook(base/'SAS卡RAID卡测试用例V1.0_20260624.xlsx',data_only=True)['RAID卡测试用例']
existing={int(m.group(1)):p for p in base.iterdir() if p.is_dir() and (m:=re.match(r'^(\d+)、',p.name))}
main={}; subpaths=[]; current_no=None; current_sub=None
for r in range(2,73):
 n,title,sub,step=[s.cell(r,c).value for c in (1,2,3,4)]
 if n is not None:
  current_no=int(n);current_sub=None
  main[current_no]=existing.get(current_no,base/f'{current_no}、{str(title).strip()}')
 if sub is not None: current_sub=str(sub).strip()
 if current_no==4 and (main[current_no]/'10i').is_dir(): context=main[current_no]/'10i'
 else: context=main[current_no]
 if sub is not None: subpaths.append(context/current_sub)
 if current_no==22 and step and current_sub:
  mode=str(step).splitlines()[0].strip()
  subpaths.append(main[current_no]/current_sub/mode)
targets=set(main.values())|set(subpaths)
invalid=[str(p.relative_to(base)) for p in targets if any(c in p.name for c in '<>:"/\\|?*') or p.name.endswith(('.', ' '))]
if invalid: raise SystemExit('Invalid Windows folder names: '+repr(invalid))
missing=sorted((p for p in targets if not p.exists()),key=lambda p:(len(p.parts),str(p).casefold()))
plan={'created_at':'2026-10-10 Asia/Shanghai','workbook':'SAS卡RAID卡测试用例V1.0_20260624.xlsx','sheet':'RAID卡测试用例','main_item_count':len(main),'unique_target_count':len(targets),'existing_target_count':len(targets)-len(missing),'missing_to_create_count':len(missing),'created_paths':[str(p.relative_to(base)) for p in missing],'existing_content_moved':False,'invalid_names':invalid}
(out/'case_folder_structure_plan.json').write_text(json.dumps(plan,ensure_ascii=False,indent=2),encoding='utf-8')
for p in missing: p.mkdir(parents=True,exist_ok=True)
plan['created_actual_count']=sum(1 for rel in plan['created_paths'] if (base/rel).is_dir())
plan['all_targets_exist']=all(p.is_dir() for p in targets)
(out/'case_folder_structure_plan.json').write_text(json.dumps(plan,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({k:v for k,v in plan.items() if k not in ('created_paths','invalid_names')},ensure_ascii=False,indent=2))
if not plan['all_targets_exist']: raise SystemExit(2)
