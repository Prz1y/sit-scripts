from pathlib import Path
p=Path('outputs/20261022_BMC网页补证更新/apply_preserving.py')
s=p.read_text(encoding='utf-8')
s=s.replace("assert {c for c in old_cells if old_cells[c]!=new_cells[c]}==set(changes)","expected_changed={c for c,v in changes.items() if baseline['values'][c]!=v}\nassert {c for c in old_cells if old_cells[c]!=new_cells[c]}==expected_changed")
lines=s.splitlines();i=next(i for i,l in enumerate(lines) if l=='for r in [32,33,34]:');assert lines[i+1].lstrip().startswith('xml=re.sub');del lines[i:i+2]
s='\n'.join(lines)+'\n'
s=s.replace("assert all(after['RAID卡测试用例'].row_dimensions[r].height==160 for r in [32,33,34])", "assert all(after['RAID卡测试用例'].row_dimensions[r].height==before['RAID卡测试用例'].row_dimensions[r].height for r in [32,33,34])")
p.write_text(s,encoding='utf-8')
