from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from datetime import datetime,timezone,timedelta
import json,re,hashlib,collections,shutil
O=Path(__file__).parent;BASE=O.parent.parent;R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i');ROOT=R/'22、性能测试/HDD性能测试/2、满盘RAID0模式性能测试/20261022_host176_12RAID0';B=BASE/'恢复副本_20261022_清理前/20261023_RAID0补充';B.mkdir(parents=True,exist_ok=True)
sha=lambda b:hashlib.sha256(b).hexdigest()
# Complete native evidence is checked before source narrative cleanup.
files=list((ROOT/'json').glob('*.json'));assert len(files)==288;devices=set();groups=collections.Counter();bw=collections.defaultdict(list)
for p in files:
 j=json.loads(p.read_text(encoding='utf-8'));g=j['global options'];devices.add(g['filename']);assert g['runtime']=='300' and g['ramp_time']=='30' and g['direct']=='1'
 for v in j['jobs']:
  assert v['error']==0;o=v['job options'];groups[(o['rw'],o['bs'],o['numjobs'],o['iodepth'])]+=1
  if o['bs'].lower()=='1m' and o['rw'] in ['read','write']:bw[o['rw']].append((v['read']['bw_bytes']+v['write']['bw_bytes'])/1e6)
assert len(devices)==12 and len(groups)==24 and set(groups.values())=={12}
stats={k:{'min':min(v),'mean':sum(v)/len(v),'max':max(v),'sum':sum(v),'n':len(v)} for k,v in bw.items()}
facts={'json_count':288,'disks':sorted(devices),'groups':24,'zero_error':288,'ramp_time_s':30,'runtime_s':300,'seq_1m_MB_s':stats,'start':'2026-10-22 20:36:11 +08:00','end':'2026-10-22 22:48:51 +08:00'}
(O/'raid0_performance_verified.json').write_text(json.dumps(facts,ensure_ascii=False,indent=2),encoding='utf-8')
quarantine=[];target=ROOT/'结果说明.md'
for p in ROOT.rglob('*'):
 if not p.is_file():continue
 if p.suffix.lower() in ['.sh','.py','.mjs','.pyc'] or p.name in ['执行记录.md','missing_points.txt','SHA256SUMS.txt','smoke_verdict.txt']:quarantine.append(p)
affected=[target,*quarantine];manifest=[]
for p in affected:
 assert p.resolve().is_relative_to(R.resolve());rel=p.relative_to(R);b=p.read_bytes();dest=B/rel;dest.parent.mkdir(parents=True,exist_ok=True);assert not dest.exists();dest.write_bytes(b);assert sha(dest.read_bytes())==sha(b);manifest.append({'source':str(p),'backup':str(dest),'sha256':sha(b),'bytes':len(b),'action':'rewrite' if p==target else 'quarantine'})
for p in quarantine:
 expected=next(x['sha256'] for x in manifest if x['source']==str(p));assert sha(p.read_bytes())==expected;p.unlink()
head='''# 十二盘单盘RAID0性能测试结果

测试日期：2026-10-22。主机10.8.149.176，系统SN QMR805KC0006A；3260-10i /c1，卡SN P02010060AS14347，FW 2.7.0.22，驱动2.9.0.13。

12块WUH722424ALE604硬盘，槽位65:4–65:15，各建立一个单成员RAID0，12个VD均为Optimal。策略WT、nora、pdcache=off，物理盘写缓存Off。

正式矩阵20:36:11–22:48:51 +08:00，耗时2小时12分40秒。12盘×24组参数，共288/288个正式fio结果，全部error=0，脚本退出码0。direct=1、libaio、ramp_time=30s、runtime=300s。

| 1MiB参数 | 单盘最低 MB/s | 单盘平均 MB/s | 单盘最高 MB/s | 12盘合计 MB/s |
|---|---|---|---|---|
'''
for k,label in [('read','顺序读'),('write','顺序写')]:
 s=stats[k];head+=f"| {label} | {s['min']:.2f} | {s['mean']:.2f} | {s['max']:.2f} | {s['sum']:.2f} |\n"
head+='\n结果：PASS。原始fio JSON、jobfile、性能汇总CSV、XLSX及运行状态记录保存在本目录。PCIe链路16 GT/s ×8。\n'
target.write_text(head,encoding='utf-8')
record={'time':datetime.now(timezone(timedelta(hours=8))).isoformat(),'recovery':str(B),'changes':manifest,'facts':facts,'final_record_sha256':sha(target.read_bytes())}
(O/'resume_cleanup.json').write_text(json.dumps(record,ensure_ascii=False,indent=2),encoding='utf-8')
# Extend only the performance archive; the other 21 staged archives are reused.
sys_path=O/'build_packages.py';source=sys_path.read_text(encoding='utf-8');allow_source=source[source.index('named=re.compile'):source.index('add={')];env={'re':re,'Path':Path,'json':json};exec(allow_source,env);allow=env['allow']
packages=json.loads((O/'packages.json').read_text(encoding='utf-8'));pack=next(x for x in packages if x['project']==22);p=O/'delivery_staged/测试结果附件'/pack['package'];tmp=O/'raid0_updated.zip';ledger=json.loads((O/'package_ledger.json').read_text(encoding='utf-8'));newrows=[]
with ZipFile(p) as old,ZipFile(tmp,'w',ZIP_DEFLATED,compresslevel=6) as z:
 for n in old.namelist():z.writestr(n,old.read(n))
 for f in sorted(ROOT.rglob('*')):
  if not f.is_file():continue
  b=f.read_bytes();name=str(f.relative_to(R)).replace('\\','/')
  if not allow(name,b):continue
  z.writestr(name,b);newrows.append({'project':22,'package':pack['package'],'member':name,'source':str(f),'sha256':sha(b),'bytes':len(b)})
with ZipFile(tmp) as z:assert z.testzip() is None;count=len(z.namelist())
shutil.copy2(tmp,p);pack.update({'count':count,'sha256':sha(p.read_bytes()),'bytes':p.stat().st_size});ledger+=newrows
(O/'packages.json').write_text(json.dumps(packages,ensure_ascii=False,indent=2),encoding='utf-8');(O/'package_ledger.json').write_text(json.dumps(ledger,ensure_ascii=False,indent=2),encoding='utf-8')
print('RAID0_VERIFIED',len(files),len(devices),len(groups),'QUARANTINED',len(quarantine),'ADDED_MEMBERS',len(newrows),'TOTAL_PERF_MEMBERS',count)
