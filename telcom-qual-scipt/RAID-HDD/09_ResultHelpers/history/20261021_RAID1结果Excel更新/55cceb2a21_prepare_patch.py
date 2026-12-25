from pathlib import Path
p=Path('outputs/20261021_bootdrive_Excel更新/apply_preserving.py')
s=p.read_text(encoding='utf-8')
s=s.replace("assert set(changes)=={'F39','G39','H39'}", "assert set(changes)=={f'{c}{r}' for r in [32,33,34] for c in 'FGH'}")
s=s.replace("assert changes['G39']=='P'", "assert all(changes[f'G{r}']=='Pending' for r in [32,33,34])")
old='''xml=re.sub(r'(<row\b[^>]*\br="39"[^>]*\bht=)"[^"]*"',r'\g<1>"180"',xml)'''
# Locate the existing single row-height patch directly to avoid altering other constants.
lines=s.splitlines()
i=next(i for i,l in enumerate(lines) if l.startswith('xml=re.sub('))
lines[i:i+1]=['for r in [32,33,34]:', '''    xml=re.sub(r'(<row\b[^>]*\br="'+str(r)+r'"[^>]*\bht=)"[^"]*"',r'\g<1>"160"',xml)''']
s='\n'.join(lines)+'\n'
s=s.replace("assert after['RAID卡测试用例'].row_dimensions[39].height==180", "assert all(after['RAID卡测试用例'].row_dimensions[r].height==160 for r in [32,33,34])")
s=s.replace("'更新条目':1", "'更新条目':3")
Path('outputs/20261021_RAID1结果Excel更新/apply_preserving.py').write_text(s,encoding='utf-8')
