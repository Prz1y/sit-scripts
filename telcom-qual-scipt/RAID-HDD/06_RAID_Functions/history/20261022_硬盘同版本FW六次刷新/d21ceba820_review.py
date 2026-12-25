from pathlib import Path
import json,re,difflib
p=Path(__file__).parent;r=p/'raw';results=[]
def smart(f):
 text=f.read_text();raw=text.split('Smart Data Info /c1/e65/s6 =',1)[1]
 data=bytes.fromhex(' '.join(re.findall(r'\b[0-9A-F]{2}\b',raw)))
 assert len(data)==512 and sum(data)%256==0
 attrs={}
 for offset in range(2,362,12):
  a=data[offset:offset+12]
  if a[0]:attrs[str(a[0])]={'current':a[3],'worst':a[4],'raw_hex':a[5:11].hex(),'raw':int.from_bytes(a[5:11],'little')}
 return attrs
for label in ['upgrade01','upgrade02','upgrade03','downgrade01','downgrade02','downgrade03']:
 d=r/label
 if not (d/'end.txt').exists():continue
 checks={};logs={};a=smart(d/'before/smart.txt');b=smart(d/'after/smart.txt')
 checks['download_success']=(d/'download_exit.txt').read_text().strip()=='0' and bool(re.search(r'Status\s*=\s*Success',(d/'download.txt').read_text()))
 for phase in ['before','after']:
  text=(d/phase/'disk.txt').read_text()
  checks[phase+'_identity']=bool(re.search(r'SN\s*=\s*66JP6XEL',text)) and bool(re.search(r'Firmware Revision\s*=\s*LVGAWHA2',text))
  for field in ['Media Error Count','Other Error Count','Predictive Failure Count']:checks[phase+'_'+field]=bool(re.search(re.escape(field)+r'\s*=\s*0\b',text))
 for attr in ['5','184','188','196','197','198','199']:checks['SMART_'+attr+'_unchanged']=a[attr]['raw_hex']==b[attr]['raw_hex']
 for field in ['boot_id','lsblk','sel','mounts']:checks[field+'_unchanged']=(d/'before'/(field+'.txt')).read_bytes()==(d/'after'/(field+'.txt')).read_bytes()
 for log in ['dmesg','messages']:
  old=(d/'before'/(log+'.txt')).read_text().splitlines();new=(d/'after'/(log+'.txt')).read_text().splitlines()
  added=[l[2:] for l in difflib.ndiff(old,new) if l.startswith('+ ')]
  (d/(log+'_new.txt')).write_text('\n'.join(added)+'\n',encoding='utf-8')
  logs[log]={'new_line_count':len(added),'candidates':[l for l in added if re.search(r'error|fail|warn|timeout|fault|panic|oops|BUG:',l,re.I)]}
 checks['controllers_optimal']=len(re.findall(r'Controller Status\s*=\s*Optimal',(d/'after/controllers.txt').read_text()))==2
 checks['twelve_UGood']=len(re.findall(r'^\s*\|65:\d+ .*\|UGood ',(d/'after/controllers.txt').read_text(),re.M))==12
 checks['zero_VD']=len(re.findall(r'Virtual Drives Count\s*=\s*0',(d/'after/controllers.txt').read_text()))==2
 results.append({'round':label,'checks':checks,'smart_before':a,'smart_after':b,'logs':logs,'start':(d/'start.txt').read_text().strip(),'end':(d/'end.txt').read_text().strip()})
(p/'review.json').write_text(json.dumps(results,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps([{'round':x['round'],'failed_checks':[k for k,v in x['checks'].items() if not v],'logs':x['logs']} for x in results],ensure_ascii=False,indent=2))
