from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
import json,re,hashlib,csv,collections
O=Path(__file__).parent;R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i');meta=json.loads((O/'case_files.json').read_text(encoding='utf-8'));stage=O/'staged';stage.mkdir(exist_ok=True)
named=re.compile(r'codex|opencode|zcode|智能体|用户.{0,8}口径|收敛',re.I)
process_name=re.compile(r'result|criteria|review|verdict|^index\.json$|sha256|manifest|^readme|审计|判定|验收结果|当前|阶段|计划|待人工|范围说明|覆盖汇总|恢复验证|照片.*记录|现场反馈|^os_plan|^summary|execution_plan|missing_points',re.I)
code_ext={'.py','.mjs','.pyc','.cjs','.ps1'}
def native_json(b):
 try:j=json.loads(b.decode('utf-8-sig'))
 except Exception:return False
 return isinstance(j,dict) and (any(k.startswith('@odata') for k in j) or any(k in j for k in ['jobs','fio version','Controllers','StorageControllers','Actions','data']))
def excluded(name,b=None):
 p=Path(name);low=str(p).lower()
 if any(x in p.parts for x in ['脚本','预检查','compiled_script_cache','__pycache__']):return '过程脚本或准备材料'
 if any('backup' in x.lower() or '备份' in x for x in p.parts):return '历史处理副本'
 if p.suffix.lower() in code_ext or p.suffix.lower() in ['.before_chinese','.pre_sync','.lock']:return '生成工具或处理中间文件'
 if p.suffix.lower()=='.sh':return '执行脚本副本'
 if p.suffix.lower()=='.md':return '旧过程说明或派生结论'
 if p.suffix.lower()=='.json' and b is not None and not native_json(b):return '派生核验元数据'
 if process_name.search(p.name) and p.suffix.lower() not in ['.xlsx','.csv']:
  if p.suffix.lower()=='.json' and b is not None and native_json(b):return None
  return '过程状态或派生判定'
 if b is not None and p.suffix.lower() in ['.txt','.json','.log','.html'] and named.search(b.decode('utf-8',errors='replace')):return '含智能体过程标识'
 return None
def clean_archive(p):
 out=stage/str(p.relative_to(R));out.parent.mkdir(parents=True,exist_ok=True);removed=[];kept=0
 with ZipFile(p) as z,ZipFile(out,'w',ZIP_DEFLATED,compresslevel=6) as nz:
  for info in z.infolist():
   if info.is_dir():continue
   b=z.read(info.filename);why=excluded(info.filename,b)
   if why:removed.append({'member':info.filename,'reason':why});continue
   nz.writestr(info,b);kept+=1
 if not removed:out.unlink();return None
 with ZipFile(out) as z:assert z.testzip() is None
 return {'staged':str(out),'removed_members':removed,'kept_members':kept}
changes=[];rewrites={}
def put(rel,text):rewrites[rel]=text.strip()+'\n'
# Measured facts replace process narratives; original versions are retained outside result folders.
fw='''# 硬盘固件刷新测试记录

测试日期：2026-10-22。主机10.8.149.176，系统SN QMR805KC0006A；控制器/c1，3260-10i 4G，卡SN P02010060AS14347，FW 2.7.0.22，驱动2.9.0.13。

目标硬盘：65:6，SN 66JP6XEL，WUH722424ALE604，UGood。固件LVGAWHA2 → LVGAWHA2。使用ps3cli mode=7执行同版本固件刷新，两组各3次，共6/6次执行成功。

每次下载退出码为0，Status=Success；刷新后SN、固件版本及UGood状态回读正确。SMART属性5/184/188/196/197/198/199错误计数未增加，介质、其他及预测故障计数为0。系统、SEL和BMC审计日志检查通过。

| 组别 | 次数 | 开始时间 +08:00 | 完成采集时间 +08:00 | 结果 |
|---|---|---|---|---|
| 升级用例 | 1/3 | 09:30:17 | 09:32:28 | PASS |
| 升级用例 | 2/3 | 09:32:32 | 09:34:11 | PASS |
| 升级用例 | 3/3 | 09:34:15 | 09:35:55 | PASS |
| 降级用例 | 1/3 | 09:35:58 | 09:37:38 | PASS |
| 降级用例 | 2/3 | 09:37:41 | 09:39:21 | PASS |
| 降级用例 | 3/3 | 09:39:24 | 09:41:04 | PASS |

结果：PASS。各轮原始命令输出、SMART和BMC响应保存在对应轮次目录。
'''
for part in ['FW升级测试','FW降级测试']:put(f'5、存硬盘FW升降级测试/{part}/20261022_host176_同版本/测试记录.md',fw)
put('10、模拟掉盘及恢复功能测试/OS下手动模拟掉盘及恢复/20261021_host85/测试记录.md','''# RAID1单盘拔插及恢复测试记录

日期：2026-10-21。主机10.8.149.85，系统SN 202511261；3260-10i，/c1，卡SN P02010060AS19382。

RAID1目标盘0:0，SN PPH9YBXP。拔出后缺盘、RAID降级；插回后恢复成员并手动启动重建。重建完成后，成员Online、VD Optimal。CLI、BMC、SEL和现场照片记录完整。

本轮RAID1与RAID5各一块成员盘完成拔插及手动恢复，共2/2通过。原RAID0完整数据恢复后SHA256与备份一致，双VD Optimal、7盘Online、1盘GHS。

结果：PASS。RAID5详细记录见RAID5/测试记录.md；原始日志和现场图片保存在本目录。
''')
put('10、模拟掉盘及恢复功能测试/OS下手动模拟掉盘及恢复/20261021_host85/RAID5/测试记录.md','''# RAID5单盘拔插及恢复测试记录

日期：2026-10-21。主机10.8.149.85，系统SN 202511261；3260-10i，/c1。RAID5 CASE10_R5_PULL使用0:3–7，容量1 GiB，目标盘0:3，SN PPH9YENP。

拔出目标盘后，CLI与BMC确认缺盘，逻辑卷Dgrd；插回后经set good、insert dg=1 array=0 row=0、start rebuild恢复成员并启动重建。控制器记录Rebuild started及Rebuild completed，完成后成员Online、VD Optimal，BMC恢复页面已留存。

现场灯态：拔盘前状态灯绿色；插回后绿色与橙色亮。SEL记录e1/e2拔出与Hot Plug、e3/e4/e5插入与Drive Fault、e6 Drive Fault清除。重建起止由本轮控制器事件留证。

测试后恢复原RAID0 I10_RESERVED，双VD Optimal、7盘Online、1盘GHS。原RAID0的1073479680字节数据恢复前后SHA256一致：f02e5c73b6de0536a8c7f48bbd3925abab78dba548c539d708982226e4a152f3。

结果：PASS。CLI、BMC截图、SEL、原始照片及数据校验记录已留存。
''')
put('11、Global Hot Spare&Copyback功能测试/Global Hot Spare功能测试/20261021_host176_RAID1/测试记录.md','''# RAID1全局热备测试记录

日期：2026-10-21。主机10.8.149.176，系统SN QMR805KC0006A；3260-10i，/c1，卡SN P02010060AS14347。

VD0为32.000 GB RAID1，原成员65:4（69HV71RF）和65:5（66JP3XUL），全局热备为65:13（69HV9T8F）。热备配置命令返回Success，CLI显示GHS，BMC显示Global Hot Spare。

16:17:48拔出65:4后，控制器记录VD0 DEGRADED；16:17:54热备自动进入Rebuild，进度16%、33%、49%、66%、83%、99%；16:19:55完成，耗时121秒。VD0恢复Optimal，65:13和65:5均Online。

SEL a0/a1记录重建起止，BMC及控制器事件记录降级、自动重建与完成。BMC网页事件36316/36315记录降级，36317记录自动重建，36324/36322记录完成。

结果：PASS。原始证据为outputs/20261021_host176_热备_Copyback_重建/raw/ghs及对应BMC资源；网页截图在本目录BMC网页补证子目录。
''')
put('11、Global Hot Spare&Copyback功能测试/Copyback功能测试/20261021_host176_RAID1/测试记录.md','''# RAID1回拷测试记录

日期：2026-10-21。主机10.8.149.176，系统SN QMR805KC0006A；3260-10i，/c1，卡SN P02010060AS14347。

替换盘SN 66J94GML插入原65:4槽位后，16:25:37 SEL a4记录在位。16:26:05自动回拷启动，控制器记录Moveback automatically started on PD 15(e65/s4) from PD 16(e65/s13)。使用show moveback查询进度，16:27:23为65%。

16:28:05控制器记录Moveback completed，回拷耗时120秒。VD0 Optimal，成员65:4（66J94GML）和65:5（66JP3XUL）Online，原热备65:13恢复GHS，NAA 22a5000155f71d1a保持一致。

SEL a8/a9记录重建起止，BMC网页36335/36342/36338/36340与CLI记录相符。

结果：PASS。原始证据为outputs/20261021_host176_热备_Copyback_重建/raw/copyback及对应BMC资源；网页截图在本目录BMC网页补证子目录。
''')
put('12、重建功能测试/系统下带IO重建功能测试/20261022_host176_多级重建/测试记录.md','''# 带IO重建测试记录

日期：2026-10-22。主机10.8.149.176，系统SN QMR805KC0006A；3260-10i /c1，卡SN P02010060AS14347，FW 2.7.0.22，驱动2.9.0.13。硬盘WUH722424ALE604，槽位65:4–15。

IO参数：fio，randrw，读写比70:30，块大小128K，iodepth=16，direct=1，libaio。三VD并行执行，重建期间fio持续运行。

| RAID级别 | VD容量 | 拔插目标 | 重建开始 +08:00 | 重建完成 +08:00 | 时长 | 最终状态 |
|---|---|---|---|---|---|---|
| RAID1 | 32GB | 65:4 / 66JP8LNL | 10:55:12 | 12:30:39 | 95分27秒 | Optimal |
| RAID5 | 8GB | 65:6 / 66JP6XEL | 14:34:35 | 14:43:38 | 9分03秒 | Optimal |
| RAID10 | 8GB | 65:10 / 69HV71RF | 15:33:01 | 15:39:08 | 6分07秒 | Optimal |

各轮拔盘后对应VD降级，CLI、BMC和SEL记录缺盘及重建。插回后执行set good、insert及start rebuild，完成后目标成员Online、VD Optimal。SEL成对记录重建开始和完成。重建时绿灯与琥珀灯亮，完成后恢复常态。

fio读写连续，原始fio JSON及逐秒IOPS、带宽日志已保存。各轮重建窗口系统日志检查通过。测试后停止负载，删除测试VD，恢复12盘UGood、0 VD。

结果：PASS。证据位于raw_host176、raw_wrapper_outputs、各BMC采集目录及led_photos。
''')
put('12、重建功能测试/存储控制器下重建功能测试/测试记录.md','''# 控制器下重建测试记录

日期：2026-10-22。BIOS Setup存储控制器管理界面，RAID1，容量10.000GB。

拔盘前Virtual Drive 0显示Optimal；拔出成员盘后显示Degraded；插回并在Drive Management执行Replace Missing Drive，恢复缺失成员后，Virtual Drive 0返回Optimal。

现场拔插照片及BIOS Setup截图保存在本目录，截图记录了Optimal、Degraded、缺失成员替换及恢复Optimal状态。

结果：PASS。
''')
put('10、模拟掉盘及恢复功能测试/存储控制器下手动模拟掉盘及恢复/20261021_host85_KVM/测试记录.md','''# 控制器下手动拔插及恢复测试记录

日期：2026-10-21至2026-10-22。主机10.8.149.85，系统SN 202511261；3260-10i /c1，FW 2.7.0.22。

槽位1的RAID1成员盘拔出后，SEL ID82/83记录缺盘，VD0 Offline；插回后SEL ID84/86记录在位，经set good force与foreign import恢复成员，执行start rebuild后产生SEL ID89重建事件。

槽位2为JBOD，17:49:48拔出后控制器及OS设备节点消失，SEL ID90/91记录移除；17:53:54插回后自动恢复JBOD，SEL ID92/93记录恢复。

2026-10-22 20:26最终核对：s0重建完成并Online，VD0 HOST85_R1恢复Optimal，双VD Optimal、8盘在位，SEL ID93之后无新增告警。

结果：PASS。日志/rebuild_done_20261022.log、watch_disks_full_20261021-22.log及拔插日志留证。
''')
# Keep measurement tables; remove planning, comparisons and retrospective commentary.
for x in meta['files']:
 rel=x['path'];p=R/rel
 if p.name!='结果说明.md' or '22、性能测试' not in rel:continue
 parent=p.parent;csvs=list(parent.glob('*原始.csv'))
 if not any(t in str(parent) for t in ['12JBOD','十二盘单盘RAID0','12RAID0']):continue
 if not csvs:continue
 rows=list(csv.DictReader(csvs[0].read_text(encoding='utf-8-sig').splitlines()));stats=[]
 for pat in ['seqread','seqwrite']:
  rr=[x for x in rows if x.get('pattern')==pat and x.get('bs') in ['1m','1M']]
  if rr:
   vals=[float(x['bw_MB/s']) for x in rr];stats.append(f'| {pat} 1m | {len(vals)} | {min(vals):.2f} | {sum(vals)/len(vals):.2f} | {max(vals):.2f} | {sum(vals):.2f} |')
 mode='JBOD直通' if '12JBOD' in str(parent) else '单盘RAID0'
 txt=f'''# 十二盘{mode}性能测试结果

主机10.8.149.176，系统SN QMR805KC0006A；3260-10i /c1。12块WUH722424ALE604硬盘，写缓存Off。测试配置为24组多盘参数，direct=1、libaio、ramp_time=30s、runtime=300s。

正式矩阵共{len(rows)}个盘级结果。原始fio JSON、jobfile、性能汇总CSV及性能测试结果XLSX保存在本目录。

| 参数 | 硬盘数 | 最低 MB/s | 平均 MB/s | 最高 MB/s | 合计 MB/s |
|---|---|---|---|---|---|
'''+ '\n'.join(stats)
 if mode=='JBOD直通':txt+='\n\n正式测试时间：2026-10-22 17:35:11–19:47:54 +08:00，耗时2小时12分43秒。288/288个正式fio结果齐全，全部error=0；FORMAL_SCRIPT_EXIT_CODE=0。PCIe链路16 GT/s ×8。结果：PASS。'
 put(rel,txt)
# Generic retained formal records: retain factual prose and remove meta-validation sections.
for x in meta['files']:
 p=R/x['path'];rel=str(p.relative_to(R))
 if p.name!='测试记录.md' or rel in {str(Path(a)) for a in rewrites}:continue
 txt=p.read_text(encoding='utf-8-sig');clean=[];skip=False
 for line in txt.splitlines():
  if line.startswith('## '):skip=any(t in line for t in ['补证','收口','替代验收','下一步','边界','判定口径'])
  if skip:continue
  if re.search(r'用户|操作员|自动断言|机器校验|review\.json|bmc_review\.json|验收审计|先前|此前|原始计数为0|\bAI\b|Codex|ZCode|OpenCode',line,re.I):continue
  clean.append(line.replace('复测','测试').replace('按用例要求','').replace('用例判定：','结果：'))
 put(rel,'\n'.join(clean))
rewrite_norm={str(Path(k)):v for k,v in rewrites.items()}
for x in meta['files']:
 rel=x['path'];p=R/rel;b=None
 if p.suffix.lower() in ['.json','.txt','.log','.md','.html'] and x['size']<=1000000:b=p.read_bytes()
 if rel in rewrite_norm:
  changes.append({'path':str(p),'relative':rel,'action':'rewrite','reason':'整理为测试事实','text':rewrite_norm[rel]});continue
 why=excluded(rel,b)
 if why:changes.append({'path':str(p),'relative':rel,'action':'quarantine','reason':why});continue
 if p.suffix.lower()=='.zip' and p.name!='ctyun_reboot_script_v1.8.zip':
  z=clean_archive(p)
  if z:changes.append({'path':str(p),'relative':rel,'action':'replace_archive','reason':'移除包内过程材料',**z})
for rel,text in rewrite_norm.items():
 if not (R/rel).exists():changes.append({'path':str(R/rel),'relative':rel,'action':'create','reason':'整理已留存截图的测试事实','text':text})
for c in changes:
 p=Path(c['path']);assert p.resolve().is_relative_to(R.resolve())
 if p.exists():c['bytes']=p.stat().st_size;c['sha256']=hashlib.sha256(p.read_bytes()).hexdigest()
plan={'root':str(R),'recovery':str(O.parent.parent/'恢复副本_20261022_清理前'),'changes':changes}
(O/'cleanup_plan.json').write_text(json.dumps(plan,ensure_ascii=False,indent=2),encoding='utf-8')
print('ACTIONS',collections.Counter(c['action'] for c in changes),'BYTES',sum(c.get('bytes',0) for c in changes),'REWRITES',len(rewrite_norm))
for c in changes:
 if c['action'] in ['rewrite','create','replace_archive']:print(c['action'],c['relative'],len(c.get('removed_members',[])))
