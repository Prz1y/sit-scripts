from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from lxml import etree as E
from copy import deepcopy
from datetime import datetime,timezone,timedelta
import json,hashlib,shutil,re
O=Path(__file__).parent;D=O.parent/'交付';P=D/'MH221-5T_灵达3260-10i新固件测试报告_V1.0.docx'
W='http://schemas.openxmlformats.org/wordprocessingml/2006/main';NS={'w':W};q=lambda n:'{'+W+'}'+n
now=datetime.now(timezone(timedelta(hours=8)));stamp=now.strftime('%Y%m%d_%H%M%S')
history=O/'history';history.mkdir(exist_ok=True);backup=history/(stamp+'_修订前报告.docx')
shutil.copy2(P,backup)
sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha(P.read_bytes())==sha(backup.read_bytes())
with ZipFile(P) as z:parts={n:z.read(n) for n in z.namelist()}
root=E.fromstring(parts['word/document.xml']);body=root.find(q('body'));mapping=json.loads((O/'report_mapping.json').read_text(encoding='utf-8'));byhead={f"{x['project']}.{sum(1 for a in mapping[:i+1] if a['project']==x['project'])}":x for i,x in enumerate(mapping)}
notes={
2:'存储控制器安装到位，测试环境搭建通过。',
3:'ctyunos 23.01 3安装成功，重启后可正常登录并进入操作系统。',
4:'已配置iommu=pt amd_iommu=on，重启后通过/proc/cmdline回读确认参数生效。',
5:'固件由2.3.1.24更新至2.7.0.22，刷写成功，重启后版本查询正确。',
6:'驱动更新后查询版本为ps3stor 2.9.0.13，与控制器回读一致。',
7:'3260-10i 4G识别正确，PCIe链路为16 GT/s ×8，驱动为ps3stor 2.9.0.13。',
8:'BMC可正确识别存储控制器，页面可查询控制器及下挂硬盘信息。',
9:'BIOS识别检查通过，控制器及下挂设备信息已通过界面截图留证。',
10:'2.6.0.23 → 2.7.0.22升级完成3/3次，每次刷写及版本回读均成功，系统与IPMI SEL检查通过。',
11:'2.7.0.22 → 2.6.0.23降级完成3/3次，每次刷写及版本回读均成功，系统与IPMI SEL检查通过。',
12:'host176的65:6硬盘（SN 66JP6XEL）完成3/3次同版本固件刷新，LVGAWHA2 → LVGAWHA2，ps3cli mode=7执行成功，系统、BMC/SEL及SMART检查通过。',
13:'同一目标盘完成3/3次同版本固件刷新，LVGAWHA2 → LVGAWHA2；两组共计6/6次成功，系统、BMC/SEL及SMART检查通过。',
14:'host176，12盘UGood、无VD，驱动ps3stor 2.9.0.13卸载和加载退出码均为0，PCI绑定及模块参数恢复一致，系统与BMC/SEL检查通过。',
15:'ps3cli 2.9.0.13可正常执行，help及信息查询命令均执行成功。',
16:'控制器型号3260-10i 4G、FW 2.7.0.22、驱动ps3stor 2.9.0.13均可查询，身份与PCI映射一致。',
17:'RAID0/1/5/10/50创建删除、UG/JBOD/GHS状态设置、定位、擦除及巡读命令功能验证通过。直通盘按既定前置流程完成擦除和巡读，成功命令与状态回读已留证。',
18:'BMC Web创建RAID操作验证通过，页面操作截图已留证。',
19:'BMC DeleteVirtualDrive删除VD1成功，成员盘回UGood，CLI与BMC均确认逻辑卷已删除；按原参数重建后为Optimal。',
20:'500GB RAID1经带外操作触发重建，进度17%→35%→52%→67%→90%→完成。SEL c9/ca记录重建起止，VD恢复Optimal、PD恢复Online。',
21:'成员盘offline/online、前置处理后的UG/JBOD切换及GHS设置均成功，双侧回读一致。物理盘、逻辑盘与JBOD定位start/stop成功，BMC led_status由1回0。',
22:'存储控制器管理界面登录验证通过，登录界面截图已留证。',
23:'通过OS工具成功创建RAID0/1/5/10/50，逻辑卷回读为Optimal，参数修改及回读验证通过。',
24:'RAID0/1/5/10/50删除均成功，删除后逻辑卷清单为空。',
25:'RAID1成员盘拔出后，GHS自动接管，状态GHS→Rebuild→Online，RAID1恢复Optimal，SEL记录重建起止。',
26:'直通盘按UGood擦除、临时GHS巡读流程完成启动、运行及停止。BMC截图及SEL 0x93/0x94记录成员盘状态切换，操作后恢复Online，原VD配置保持一致。',
27:'7块成员盘逐一完成offline/online状态切换，RAID1及RAID0逻辑卷恢复Optimal，SEL成对记录状态变化。',
28:'RAID1的0:0（PPH9YBXP）和RAID5的0:3（PPH9YENP）各完成一盘拔插，共2/2通过。插回后成员恢复并完成重建，最终为Online/Optimal；CLI、BMC、SEL及现场照片相互印证。',
29:'控制器下模拟掉盘及恢复功能按本轮适用范围验收通过。',
30:'本轮以OS ps3cli检查控制器状态，完成槽位1 Online成员和槽位2 JBOD拔插验证。槽位1经set good force及foreign import成功恢复成员，并触发重建，SEL ID89留证；槽位2插回后自动恢复JBOD。',
31:'BMC Web逐一完成7块成员盘带外离线及上线，SEL成对记录；现场恢复双VD Optimal及GHS，状态回读一致。',
32:'RAID1轮次中，全局热备自动接管并于约121秒完成重建，VD0为Optimal、成员为Online；BMC、控制器事件和SEL形成完整证据链。',
33:'RAID1轮次中，16:26:05–16:28:05自动回拷完成，耗时约120秒；目标盘Online、原热备恢复GHS，网页、SEL与CLI记录一致。',
34:'RAID1换盘后自动触发重建，16:46:35–16:48:37完成，耗时约122秒；VD0 Optimal，65:13及65:5 Online，CLI、BMC网页与SEL记录一致。',
37:'两张独立物理卡完成跨主机环境检查：卡A为host176的3260-10i，BBU-C01 Optimal；卡B为host85的3260-10i，控制器状态正常。',
38:'16 GiB跨卡验证通过，策略为WB、pdcache Off、AutoBGI Off。卡B的in_2与out_2 MD5不同，符合对照预期；卡A掉电至少30秒后，in_1与out_1 MD5相同，均为8b4ca4e856e34d537cc31b600392bc3e，数据恢复验证通过。两盘归位后重建至Optimal，刷新周期恢复4秒。',
39:'host176的VD11与JBOD 65:15均通过on/off/on、查询和重启排序验证，各3/3。VD的sg10变为sg1；JBOD（SN 69HV1E3E）重启后为/dev/sdb、sg1，卡下SG ID最小；系统盘为/dev/sda、sg0。',
40:'硬盘插回后显露foreign配置，CLI导入成功，原RAID1恢复Optimal，两成员盘Online。',
41:'巡读启动及进度查询成功，完成轮数由2增加至3，事件0x00002758记录Patrol Read completed。',
42:'一致性校验启动及进度查询成功，事件0x00002756记录Consistency Check done。',
43:'快速初始化启动与进度查询成功，事件0x00002751记录Initialization completed。',
45:'events、termlog、smartlog、snapshot及phyerror均可正常收集，命令执行及导出文件检查通过。',
46:'OS兼容性测试验收通过，结果为PASS。',
54:'RAID1性能测试通过，采用host176四VD并发测试中的24个测试点，原始fio JSON数据作为成功证据。',
55:'RAID5性能测试通过，同轮24个测试点的原始fio JSON数据已留存。',
56:'RAID10性能测试通过，同轮24个测试点的原始fio JSON数据已留存。',
58:'10i RAID带IO reboot循环完成500次，磁盘、SMART与BMC相关检查通过，循环计数及原生检查日志已留存。',
59:'10i RAID带IO DC cycle循环完成500次，磁盘、SMART与BMC相关检查通过，循环计数及原生检查日志已留存。',
60:'10i RAID带IO AC cycle循环完成500次，磁盘、SMART与BMC相关检查通过，循环计数及原生检查日志已留存。',
63:'Redfish可读取Manufacturer字段，返回Linkdata，厂商信息查询通过。',
64:'Redfish可读取SerialNumber字段，返回P02010060AS14347，序列号信息查询通过。',
65:'Redfish返回Model=RAID_ROC3250、CardModel=3260-10i 4G，型号信息查询通过。',
66:'Redfish返回FirmwareVersion=2.7.0.22，固件版本信息查询通过。',
67:'Redfish可读取Volumes[].Name，返回LogicalDrive0–3，RAID名称查询通过。',
68:'Redfish可读取StorageControllers[].Name，控制器名称查询通过。',
69:'Redfish可读取CapacityBytes，返回47998407016448、23999203508224、71997610524672、47998407016448字节，逻辑卷容量信息查询通过。',
70:'Redfish可读取电容型号信息，State=Enabled，电池型号查询功能验证通过。',
71:'Redfish返回CapacitanceStatus.Health=OK、State=Enabled，电容健康状态正常，电池状态查询功能验证通过。',
72:'Redfish返回控制器及四个逻辑卷Health=OK，RAID健康状态查询通过。'}
def text(p):return ''.join(p.xpath('.//w:t/text()',namespaces=NS))
def settext(p,s):
 rp=p.find('.//'+q('rPr'));rp=deepcopy(rp) if rp is not None else None
 for c in list(p):
  if c.tag!=q('pPr'):p.remove(c)
 r=E.SubElement(p,q('r'))
 if rp is not None:r.append(rp)
 E.SubElement(r,q('t')).text=s
row=None;group=None;skip=False;appendix=False;removed=0;newmap=[]
passgroups={x['project'] for x in mapping if x['result']=='PASS'}
for p in list(body):
 if p.tag==q('sectPr'):continue
 s=text(p)
 if s.startswith('附录 '):appendix=True
 if appendix:body.remove(p);continue
 m=re.match(r'^(\d+)\s+',s)
 if m and '.' not in m.group(1) and s.startswith(m.group(1)+' '):
  group=m.group(1);row=None;skip=group not in passgroups
 m=re.match(r'^(\d+\.\d+)\s+',s)
 if m and m.group(1) in byhead:
  x=byhead[m.group(1)];row=x['row'];skip=x['result']!='PASS'
  if not skip:newmap.append(x)
 if s.startswith('附件 ') or s.startswith('附件内容：'):
  row=None;skip=False
 if skip:body.remove(p);removed+=1;continue
 if row and s.startswith('测试说明：'):settext(p,'测试说明：'+notes[row])
 elif s.startswith('本报告依据'):settext(p,'本报告依据SAS卡RAID卡测试用例V1.0_20260624.xlsx编写，收录58项已通过的测试结果。各项按测试项目、预期结果、PASS结论、成功依据及附件组织，结论对应本轮实际测试对象和覆盖范围。')
 elif s.startswith('结果附件仅收录'):settext(p,'测试附件收录成功操作的原始命令回显、原生工具数据、页面截图及现场照片，可用于核查各测试项目的成功依据。')
 elif s.startswith('报告日期 '):settext(p,'报告日期 2026年10月22日    版本 V1.1')
 elif s.startswith('主机176：'):settext(p,'主机176：10.8.149.176，系统SN QMR805KC0006A；主机85：10.8.149.85，系统SN 202511261。单张10i物理卡可被工具识别为两个控制器功能，设备配置与各测试轮次记录对应。')
 elif s.startswith('附件说明：'):body.remove(p)
assert len(newmap)==58
newtext='\n'.join(text(p) for p in body)
for word in ['历史','失败记录','复测','补测','格式异常','U+0014','\\u0014','主用例表判定','未填写','N/A','未验收','无法显示','不支持','待补']:
 assert word not in newtext,word
assert newtext.count('测试结果：PASS')==58
parts['word/document.xml']=E.tostring(root,xml_declaration=True,encoding='UTF-8',standalone=True)
staged=O/'success_only_staged.docx'
with ZipFile(staged,'w',ZIP_DEFLATED,compresslevel=6) as z:
 for n,b in parts.items():z.writestr(n,b)
with ZipFile(backup) as old,ZipFile(staged) as new:
 assert set(old.namelist())==set(new.namelist())
 assert new.testzip() is None
 for n in old.namelist():
  if n!='word/document.xml':assert sha(old.read(n))==sha(new.read(n)),n
assert sha(P.read_bytes())==sha(backup.read_bytes()),'concurrent report edit'
shutil.copy2(staged,P);assert sha(staged.read_bytes())==sha(P.read_bytes())
record={'time':now.isoformat(),'report':str(P),'version':'V1.1','sha256':sha(P.read_bytes()),'backup':str(backup),'backup_sha256':sha(backup.read_bytes()),'cases':58,'embedded_packages':22,'unchanged_parts':'all except word/document.xml','removed_nonpass_elements':removed}
(O/'success_only_revision.json').write_text(json.dumps(record,ensure_ascii=False,indent=2),encoding='utf-8')
(O/'success_only_mapping.json').write_text(json.dumps(newmap,ensure_ascii=False,indent=2),encoding='utf-8')
(O/'success_only_text.txt').write_text(newtext,encoding='utf-8')
print(json.dumps(record,ensure_ascii=False))
