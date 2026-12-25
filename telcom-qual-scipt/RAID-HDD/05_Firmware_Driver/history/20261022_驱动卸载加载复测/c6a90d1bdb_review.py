from pathlib import Path
import json,re,difflib
p=Path(__file__).parent;r=p/'raw';review={}
for phase1,phase2,label in [('before','unloaded','unload'),('unloaded','loaded','load')]:
 for log in ['dmesg','messages','sel']:
  a=(r/phase1/(log+'.txt')).read_text(errors='replace').splitlines();b=(r/phase2/(log+'.txt')).read_text(errors='replace').splitlines()
  new=[x[2:] for x in difflib.ndiff(a,b) if x.startswith('+ ')]
  (r/(label+'_'+log+'_new.txt')).write_text('\n'.join(new),encoding='utf-8')
  review[label+'_'+log]={'lines':len(new),'candidates':[x for x in new if re.search(r'error|fail|warn|timeout|panic|oops|BUG:',x,re.I)]}
for f in (p/'bmc_before').glob('*Entries.json'):
 a=json.loads(f.read_text())['Members'];b=json.loads((p/'bmc_after'/f.name).read_text())['Members']
 new=[x for x in b if x not in a];review[f.name]={'before':len(a),'after':len(b),'new':new}
review['journal_priority_le4']=[{'priority':x.get('PRIORITY'),'message':x.get('MESSAGE')} for l in (r/'kernel_test_window.jsonl').read_text().splitlines() if (x:=json.loads(l)) and int(x.get('PRIORITY','7'))<=4]
(p/'log_review.json').write_text(json.dumps(review,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(review,ensure_ascii=False,indent=2))
