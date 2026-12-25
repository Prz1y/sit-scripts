from pathlib import Path
p=Path('outputs/20261021_RAID1结果Excel更新/apply_preserving.py')
s=p.read_text(encoding='utf-8')
s=s.replace('os.replace(pending,target)\nassert target.read_bytes()==updated', "final_target=root/'SAS卡RAID卡测试用例V1.0_20260624_RAID1结果已更新.xlsx'\nos.replace(pending,final_target)\nassert final_target.read_bytes()==updated")
s=s.replace("'工作簿':str(target)","'工作簿':str(final_target)")
Path('outputs/20261021_RAID1结果Excel更新/save_copy_preserving.py').write_text(s,encoding='utf-8')
