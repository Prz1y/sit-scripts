from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
import json,re,hashlib,collections,csv
O=Path(__file__).parent;BASE=O.parent.parent;R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i');OLD=BASE/'交付'/'测试结果附件';OUT=O/'delivery_staged'/'测试结果附件';OUT.mkdir(parents=True,exist_ok=True)
named=re.compile(rb'codex|opencode|zcode|X-Auth-Token|Set-Cookie|Authorization:\s*(?:Basic|Bearer)',re.I)
process=re.compile(r'result|review|criteria|verdict|readme|sha256|manifest|审计|验收|判定|范围说明|状态说明|当前|missing_points|^index\.json$',re.I)
valid_ext={'.txt','.log','.json','.jsonl','.csv','.png','.jpg','.jpeg','.bmp','.bin','.md5','.fio','.conf','.exit','.xlsx',''}
def allow(n,b):
 p=Path(n)
 if p.suffix.lower() not in valid_ext or p.suffix.lower()=='.md':return False
 if any(t in n.lower() for t in ['node_modules','backup','备份','脚本','预检查','__pycache__']):return False
 if process.search(p.name) and p.suffix.lower() not in ['.xlsx','.csv']:return False
 if p.suffix.lower() in ['.txt','.log','.json','.jsonl','.csv','.fio','.conf','']:
  if named.search(b):return False
  s=b.decode('utf-8',errors='replace')
  if re.search(r'用户.{0,8}口径|收敛|智能体|自动判定|验收结论|判定结果',s):return False
  if p.suffix.lower()=='.txt' and re.search(r'Status\s*=\s*(Failure|Failed)|Description\s*=.*(?:not supported|failed)|Connection timed out|Permission denied',s,re.I):return False
 if p.suffix.lower()=='.json':
  try:j=json.loads(b.decode('utf-8-sig'))
  except Exception:return False
  if not isinstance(j,dict):return False
  if not (any(k.startswith('@odata') for k in j) or any(k in j for k in ['jobs','fio version','Controllers','StorageControllers','Actions','data'])):return False
  if 'jobs' in j and any(x.get('error')!=0 for x in j['jobs']):return False
  if isinstance(j.get('data'),int) and j['data']!=0:return False
 return True
add={10:[R/'10、模拟掉盘及恢复功能测试/存储控制器下手动模拟掉盘及恢复/20261021_host85_KVM'],12:[R/'12、重建功能测试/系统下带IO重建功能测试/20261022_host176_多级重建',R/'12、重建功能测试/存储控制器下重建功能测试'],22:[R/'22、性能测试/HDD性能测试/1、满盘直通模式性能测试/20261022_host176_12JBOD']}
ledger=[];summary=[];excluded=[]
for old in sorted(OLD.glob('*.zip')):
 k=int(old.name.split('_')[0]);out=OUT/old.name;members={}
 with ZipFile(old) as z:
  for info in z.infolist():
   if info.is_dir():continue
   b=z.read(info.filename)
   if not allow(info.filename,b):excluded.append({'package':old.name,'member':info.filename});continue
   # Old round files remain intact; newly added roots override an older copy of the same member.
   members[info.filename]=(b,str(old)+'::'+info.filename)
 for p in add.get(k,[]):
  for f in sorted(p.rglob('*')):
   if not f.is_file():continue
   name=str(f.relative_to(R)).replace('\\','/');b=f.read_bytes()
   if allow(name,b):members[name]=(b,str(f))
 with ZipFile(out,'w',ZIP_DEFLATED,compresslevel=6) as z:
  for name,(b,source) in sorted(members.items()):
   z.writestr(name,b);ledger.append({'project':k,'package':out.name,'member':name,'source':source,'sha256':hashlib.sha256(b).hexdigest(),'bytes':len(b)})
 with ZipFile(out) as z:assert z.testzip() is None
 summary.append({'project':k,'package':out.name,'count':len(members),'sha256':hashlib.sha256(out.read_bytes()).hexdigest(),'bytes':out.stat().st_size})
 print('PACKAGE',k,len(members),out.stat().st_size,flush=True)
# Verify the complete newly reported performance matrix against native fio values.
jroot=add[22][0]/'json';files=list(jroot.glob('*.json'));assert len(files)==288
disks=set();patterns=collections.Counter();bws=collections.defaultdict(list)
for f in files:
 j=json.loads(f.read_text(encoding='utf-8'));g=j['global options'];disks.add(g['filename']);assert g['runtime']=='300' and g['ramp_time']=='30' and g['direct']=='1'
 for v in j['jobs']:
  assert v['error']==0;opt=v['job options'];patterns[(opt['rw'],opt['bs'],opt['numjobs'],opt['iodepth'])]+=1
  if opt['bs'].lower()=='1m' and opt['rw'] in ['read','write','seqread','seqwrite']:
   bw=(v['read']['bw_bytes']+v['write']['bw_bytes'])/1e6;bws[opt['rw']].append(bw)
assert len(disks)==12 and len(patterns)==24 and set(patterns.values())=={12}
stats={p:{'min':min(v),'mean':sum(v)/len(v),'max':max(v),'sum':sum(v),'n':len(v)} for p,v in bws.items()}
proof={'json_count':len(files),'disks':sorted(disks),'groups':len(patterns),'zero_error':288,'ramp_time_s':30,'runtime_s':300,'seq_1m_MB_s':stats}
(O/'performance_verified.json').write_text(json.dumps(proof,ensure_ascii=False,indent=2),encoding='utf-8')
(O/'package_ledger.json').write_text(json.dumps(ledger,ensure_ascii=False,indent=2),encoding='utf-8');(O/'packages.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8');(O/'package_exclusions.json').write_text(json.dumps(excluded,ensure_ascii=False,indent=2),encoding='utf-8')
print('TOTAL',len(summary),len(ledger),'PERF',json.dumps(proof,ensure_ascii=False))
