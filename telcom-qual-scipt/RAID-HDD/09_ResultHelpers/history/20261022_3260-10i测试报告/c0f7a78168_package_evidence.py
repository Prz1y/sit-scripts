from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
import json,hashlib,re,tarfile,io,collections
O=Path(__file__).parent;BASE=O.parent;D=BASE/'交付';D.mkdir(exist_ok=True);A=D/'测试结果附件';A.mkdir(exist_ok=True)
R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
rows=next(iter(json.loads((O/'workbook.json').read_text(encoding='utf-8')).values()))[1:]
fs=json.loads((O/'files.json').read_text(encoding='utf-8'))
groups={};g=0
for x in rows:
 v=x['values']
 if v[0]:g=int(v[0]);groups[g]={'name':v[1],'rows':[],'roots':[]}
 groups[g]['rows'].append(x)
 if v[6]=='P' and v[5]:
  for s in str(v[5]).splitlines():
   p=R/s
   if p.exists() and p.is_dir():groups[g]['roots'].append(s)
overrides={
1:['1、测试环境搭建'],2:['2、版本更新测试/机器176_ps3cli.log'],3:['3、识别测试'],
4:['4、存储控制器FW升降级测试/FW升级测试','4、存储控制器FW升降级测试/FW降级测试'],
5:['outputs/20261022_硬盘同版本FW六次刷新/raw','outputs/20261022_硬盘同版本FW六次刷新/bmc_before','outputs/20261022_硬盘同版本FW六次刷新/bmc_after'],
6:['6、驱动测试/存储控制器驱动卸载加载测试/20261022_host176_UGood'],
7:['7、存储控制器管理软件测试/存储控制器管理软件安装','7、存储控制器管理软件测试/存储控制器信息检查','7、存储控制器管理软件测试/存储控制器管理工具常用命令测试'],
8:['8、存储控制器带外管理功能测试'],
9:['9、存储控制器功能测试/登录存储控制器','9、存储控制器功能测试/创建RAID功能测试/20261014_host85_OS','9、存储控制器功能测试/删除RAID功能测试/20261014_host85_OS','9、存储控制器功能测试/重建RAID功能测试/20261014_host85_热备重测','9、存储控制器功能测试/硬盘定位功能、状态设置功能测试/20261020_host85_前置条件复测','9、存储控制器功能测试/硬盘定位功能、状态设置功能测试/20261014_host85_OS'],
10:['10、模拟掉盘及恢复功能测试/OS下命令模拟掉盘及恢复/20261020_host85_OS','10、模拟掉盘及恢复功能测试/OS下手动模拟掉盘及恢复/20261021_host85','10、模拟掉盘及恢复功能测试/存储控制器下模拟掉盘及恢复','10、模拟掉盘及恢复功能测试/存储控制器下手动模拟掉盘及恢复/20261021_host85_KVM','10、模拟掉盘及恢复功能测试/带外模拟掉盘及恢复/20261020_host85_OOB'],
11:['11、Global Hot Spare&Copyback功能测试','outputs/20261021_host176_热备_Copyback_重建/raw/ghs','outputs/20261021_host176_热备_Copyback_重建/raw/copyback','outputs/20261021_host176_热备_Copyback_重建/bmc_ghs','outputs/20261021_host176_热备_Copyback_重建/bmc_ghs_complete','outputs/20261021_host176_热备_Copyback_重建/bmc_during_rebuild','outputs/20261021_host176_热备_Copyback_重建/bmc_copyback_complete'],
12:['12、重建功能测试/系统下重建功能测试/20261021_host176_RAID1','outputs/20261021_host176_热备_Copyback_重建/raw/os_noio_retry/observe','outputs/20261021_host176_热备_Copyback_重建/raw/os_noio_retry/final'],
13:['13、超级电容掉电保护测试/测试环境准备与配置/20261021_跨卡对照','13、超级电容掉电保护测试/验证超级电容掉电保护功能/20261021_跨卡对照'],
14:['14、bootdrive硬盘定序/bootdrive硬盘定序/20261021_host176_VD11','14、bootdrive硬盘定序/bootdrive硬盘定序/20261021_host176_JBOD','outputs/20261021_host176_bootdrive/raw','outputs/20261021_host176_bootdrive_JBOD/raw'],
27:['27、Redfish字段测试']}
for k,v in overrides.items():groups[k]['roots']=v
deny=re.compile(r'node_modules|backup|备份|历史|脚本|script|预检查|compiled|\.bak|失败|未完成|待执行|attempt|transport|stderr|sha256|manifest|验收|判定|审计|criteria|result|readme|current_state|status\.txt|index\.json|summary|报告|记录|说明|汇总|观察|结论|清单|对照表',re.I)
allowed={'.txt','.log','.json','.jsonl','.png','.jpg','.jpeg','.bmp','.csv','.md5','.bin'}
ledger=[];excluded=[]
def eligible(p):
 s=str(p.relative_to(R));n=p.name.lower()
 if deny.search(s):return False
 if p.suffix.lower() not in allowed:return False
 if p.suffix.lower() in {'.png','.jpg','.jpeg','.bmp'}:
  if any(x in n for x in ['terminal','终端','完整回显','原始回显','验收','判定']):return False
  # Screenshot sequences rendered from raw terminal are redundant with native logs.
  if re.search(r'_\d{3}\.png$',n):return False
 if p.suffix.lower()=='.json':
  try:j=json.loads(p.read_text(encoding='utf-8-sig'))
  except Exception:return False
  native=isinstance(j,dict) and (any(k in j for k in ['@odata.id','@odata.type','Members','jobs','fio version','StorageControllers','Actions','data']) or any(k.startswith('@odata') for k in j))
  if not native:return False
 if p.suffix.lower()=='.bin' and not ('snapshot' in s.lower()):return False
 if p.suffix.lower() in {'.txt','.log'} and p.stat().st_size<100000:
  txt=p.read_text(encoding='utf-8',errors='replace')
  if re.search(r'(?m)^# (?:测试|.*结果)|自动判定|验收结论|判定结果|"verdict"|^\s*(?:PASS|FAIL)\s*$',txt):return False
  if re.search(r'Status\s*=\s*(?:Failure|Failed)|Description\s*=.*(?:not supported|failed)|Connection timed out|Permission denied',txt,re.I):return False
 return True
for k,gr in groups.items():
 if k in [19,21,23,24,25,26]:continue
 cand=set()
 for rel in gr['roots']:
  p=R/rel
  if p.is_file():cand.add(p)
  elif p.is_dir():
   # Use prior index to avoid walking dependency junctions.
   for x in fs:
    q=R/x['path']
    if q.is_relative_to(p):cand.add(q)
 selected=[p for p in sorted(cand) if p.exists() and eligible(p)]
 if not selected:continue
 name=f'{k:02d}_{gr["name"].strip().replace("&","及")}_成功证据.zip';out=A/name
 with ZipFile(out,'w',ZIP_DEFLATED,compresslevel=6) as z:
  for p in selected:
   data=p.read_bytes();arc=str(p.relative_to(R)).replace('\\','/');z.writestr(arc,data)
   ledger.append({'project':k,'source':str(p),'member':arc,'sha256':hashlib.sha256(data).hexdigest(),'bytes':len(data),'package':name})
 with ZipFile(out) as z:assert z.testzip() is None
 gr['package']=name;gr['count']=len(selected);print(k,len(selected),out.stat().st_size)
# Native successful storage checks from the authorized 10i runs. Nested ZIPs are expanded,
# so no unexamined nested archives or agent verdicts enter the delivery.
k=24;gr=groups[k];out=A/'24_稳定性测试_成功证据.zip';n=0
with ZipFile(out,'w',ZIP_DEFLATED,compresslevel=6) as z:
 for p in (R/'24、稳定性测试-通用自动化'/'10i').glob('*.tar.gz'):
  with tarfile.open(p) as t:
   for m in t.getmembers():
    if not m.isfile():continue
    if not any(x in m.name for x in ['3.BMC_info_log.zip','4.Disk_info_log.zip','5.Smart_info_log.zip']):continue
    with ZipFile(io.BytesIO(t.extractfile(m).read())) as nested:
     for info in nested.infolist():
      if info.is_dir():continue
      b=nested.read(info.filename)
      if not b:continue
      arc=p.name.removesuffix('.tar.gz')+'/'+Path(m.name).stem+'/'+info.filename
      z.writestr(arc,b);n+=1;ledger.append({'project':24,'source':str(p)+'::'+m.name+'::'+info.filename,'member':arc,'sha256':hashlib.sha256(b).hexdigest(),'bytes':len(b),'package':out.name})
with ZipFile(out) as z:assert z.testzip() is None
gr['package']=out.name;gr['count']=n;print(24,n,out.stat().st_size)
(O/'groups.json').write_text(json.dumps(groups,ensure_ascii=False,indent=2),encoding='utf-8')
(O/'evidence_ledger.json').write_text(json.dumps(ledger,ensure_ascii=False,indent=2),encoding='utf-8')
print('PACKAGES',len(list(A.glob('*.zip'))),'FILES',len(ledger))
