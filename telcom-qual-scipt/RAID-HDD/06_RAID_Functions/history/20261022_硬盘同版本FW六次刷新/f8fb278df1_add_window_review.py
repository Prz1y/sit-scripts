from pathlib import Path
p=Path('outputs/20261022_硬盘同版本FW六次刷新/finalize.py');s=p.read_text(encoding='utf-8').replace('import json,hashlib,shutil,datetime','import json,hashlib,shutil,datetime,re,difflib')
s=s.replace("bmc={}\n",'''window={}
for name in ['dmesg','messages']:
 a=(r/'upgrade01/before'/(name+'.txt')).read_text().splitlines();b=(r/'downgrade03/after'/(name+'.txt')).read_text().splitlines()
 added=[l[2:] for l in difflib.ndiff(a,b) if l.startswith('+ ')]
 candidates=[l for l in added if re.search(r'error|fail|warn|timeout|fault|panic|oops|BUG:',l,re.I)]
 assert not candidates,(name,candidates)
 window[name]={'new_lines':len(added),'error_candidates':candidates}
 (p/('whole_window_'+name+'.txt')).write_text('\\n'.join(added)+'\\n',encoding='utf-8')
(p/'whole_window_review.json').write_text(json.dumps(window,ensure_ascii=False,indent=2),encoding='utf-8')
bmc={}
''')
p.write_text(s,encoding='utf-8')
