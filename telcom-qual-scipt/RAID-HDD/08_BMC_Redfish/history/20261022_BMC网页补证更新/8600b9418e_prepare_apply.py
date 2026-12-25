from pathlib import Path
s=Path('outputs/20261021_RAID1结果Excel更新/apply_preserving.py').read_text(encoding='utf-8')
s=s.replace("assert set(changes)=={f'{c}{r}' for r in [32,33,34] for c in 'FGH'}", "assert set(changes)=={'H32','H33','G34','H34'}")
s=s.replace("assert all(changes[f'G{r}']=='Pending' for r in [32,33,34])", "assert changes['G34']=='P'")
Path('outputs/20261022_BMC网页补证更新/apply_preserving.py').write_text(s,encoding='utf-8')
