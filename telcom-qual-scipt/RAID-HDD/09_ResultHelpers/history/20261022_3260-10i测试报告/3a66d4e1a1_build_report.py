from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from lxml import etree as E
from copy import deepcopy
import json,re,hashlib,collections
O=Path(__file__).parent;D=O.parent/'交付';R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i');REF=Path(r'D:\xwechat_files\wxid_s5siag7v8iat22_2a8f\msg\file\2026-07\天翼云紫金NVME测试报告_亿联6.4T.docx')
W='http://schemas.openxmlformats.org/wordprocessingml/2006/main';RR='http://schemas.openxmlformats.org/officeDocument/2006/relationships';PK='http://schemas.openxmlformats.org/package/2006/relationships';CT='http://schemas.openxmlformats.org/package/2006/content-types';NS={'w':W,'r':RR,'o':'urn:schemas-microsoft-com:office:office'}
def q(s):return '{'+W+'}'+s
groups=json.loads((O/'groups.json').read_text(encoding='utf-8'));ledger=json.loads((O/'evidence_ledger.json').read_text(encoding='utf-8'))
with ZipFile(REF) as z:parts={x:z.read(x) for x in z.namelist() if not x.startswith(('word/embeddings/','word/media/'))}
root=E.fromstring(parts['word/document.xml']);body=root.find(q('body'));templates=[deepcopy(x) for x in body];sect=deepcopy(body.find(q('sectPr')))
for x in list(body):body.remove(x)
def para(text,role='body',color=None,keep=False):
 idx={'h1':0,'h2':3,'result':4,'body':6,'attachment':13,'title':0}[role];src=templates[idx];p=E.Element(q('p'));pr=src.find(q('pPr'))
 if pr is not None:p.append(deepcopy(pr))
 else:pr=E.SubElement(p,q('pPr'))
 pr=p.find(q('pPr'))
 if keep or role in ['h1','h2','attachment','result','title']:E.SubElement(pr,q('keepNext'))
 # Keep the original paragraph rhythm; allow normal body text to flow across pages.
 E.SubElement(pr,q('widowControl'))
 r=E.SubElement(p,q('r'));rp=src.find('.//'+q('rPr'))
 if rp is not None:r.append(deepcopy(rp))
 else:rp=E.SubElement(r,q('rPr'))
 rp=r.find(q('rPr'))
 if role in ['h1','h2','title']:
  c=rp.find(q('color'))
  if c is None:c=E.SubElement(rp,q('color'))
  c.set(q('val'),'000000')
 if role=='title':
  pr.find(q('pStyle')).set(q('val'),'Title');sz=E.SubElement(rp,q('sz'));sz.set(q('val'),'36');E.SubElement(rp,q('b'))
 if color:
  c=rp.find(q('color'))
  if c is None:c=E.SubElement(rp,q('color'))
  c.set(q('val'),color)
 for j,line in enumerate(str(text).splitlines()):
  if j:E.SubElement(r,q('br'))
  t=E.SubElement(r,q('t'));t.set('{http://www.w3.org/XML/1998/namespace}space','preserve');t.text=line
 body.append(p);return p
def table(rows):
 t=deepcopy(templates[1]);trs=t.findall(q('tr'));head=deepcopy(trs[0]);tmpl=deepcopy(trs[1])
 widths=[1200,3400,1500,3646]
 grid=t.find(q('tblGrid'))
 for el,width in zip(grid,widths):el.set(q('w'),str(width))
 for x in trs:t.remove(x)
 for i,vals in enumerate(rows):
  tr=deepcopy(head if i==0 else tmpl)
  for c,v,width in zip(tr.findall(q('tc')),vals,widths):
   cw=c.find(q('tcPr')).find(q('tcW'));cw.set(q('w'),str(width));cw.set(q('type'),'dxa')
   p=c.find(q('p'));rp=p.find('.//'+q('rPr'));ppr=p.find(q('pPr'))
   for a in list(c):
    if a.tag!=q('tcPr'):c.remove(a)
   np=E.SubElement(c,q('p'))
   if ppr is not None:np.append(deepcopy(ppr))
   nr=E.SubElement(np,q('r'))
   if rp is not None:nr.append(deepcopy(rp))
   E.SubElement(nr,q('t')).text=str(v)
  t.append(tr)
 body.append(t)
notes={
2:'主用例表记录PASS。硬件安装与测试环境搭建按本项目用例验收。',
3:'ctyunos 23.01 3已安装，2026-10-13重启及登录验证通过。',
4:'配置iommu=pt amd_iommu=on，2026-10-13重启后回读通过。',
5:'固件由2.3.1.24更新至2.7.0.22；保留2026-09-05刷写与重启的原始命令日志。',
6:'驱动ps3stor 2.9.0.13；版本查询与控制器回读一致。',
7:'3260-10i 4G识别正常，链路16 GT/s ×8，驱动ps3stor 2.9.0.13。单张物理卡可识别为两个控制器功能，按实际物理卡计数。',
8:'主用例表记录PASS，BMC识别页面证据见附件。',9:'主用例表记录PASS，保留原BIOS识别截图。本项与后续host85的HII可见性边界分别记录。',
10:'2026-10-13，2.6.0.23 → 2.7.0.22，升级3/3次通过；系统及IPMI SEL检查完成。',
11:'2026-10-13，2.7.0.22 → 2.6.0.23，降级3/3次通过；系统及IPMI SEL检查完成。',
12:'2026-10-22，host176，65:6，硬盘SN 66JP6XEL。按已确认的同版本刷新口径完成3/3次，实际版本LVGAWHA2 → LVGAWHA2，ps3cli mode=7；无版本转换。系统、BMC/SEL及SMART检查通过。',
13:'2026-10-22，同一目标盘按已确认的同版本刷新口径完成3/3次，实际版本LVGAWHA2 → LVGAWHA2；与升级共计6/6次。系统、BMC/SEL及SMART检查通过。',
14:'2026-10-22复测：host176，12盘UGood、无VD，ps3stor 2.9.0.13。卸载与加载退出码均为0，PCI绑定及模块参数恢复一致；系统及BMC/SEL无新增相关故障。采用本轮成功证据。',
15:'现有ps3cli 2.9.0.13可执行，help及查询功能通过。',
16:'查询3260-10i 4G、FW 2.7.0.22、驱动ps3stor 2.9.0.13，身份及PCI映射已核对。',
17:'按已确认的OS命令范围记录PASS，覆盖RAID0/1/5/10/50、UG/JBOD/GHS、定位、擦除及巡读命令。直通盘擦除和巡读采用已确认前置流程；本报告仅收录成功命令及回读证据。',
18:'主用例表记录BMC Web创建RAID测试PASS，页面操作截图见附件。',
19:'2026-10-20，BMC DeleteVirtualDrive删除VD1成功，成员回UGood，CLI及BMC双侧确认；原参数重建后Optimal。删除记录位于控制器事件日志。',
20:'2026-10-20，500GB RAID1经带外离线及上线触发重建，进度17%→35%→52%→67%→90%→完成。SEL c9/ca记录重建起止，VD回Optimal、PD回Online。',
21:'2026-10-20，成员盘offline/online、前置处理后的UG/JBOD切换及GHS设置双侧回读一致。物理盘、逻辑盘、JBOD定位start/stop成功，BMC led_status由1回0。带外擦除与巡读无对应界面功能，按已确认范围记录。',
22:'主用例表记录PASS，登录界面证据见附件。',
23:'2026-10-14，按已确认OS测试范围完成RAID0/1/5/10/50创建，回读Optimal；成功参数修改及回读一并留证。',
24:'2026-10-14，RAID0/1/5/10/50删除成功，删除后逻辑卷清单为空。',
25:'2026-10-14，GHS在拔盘后自动接管，状态GHS→Rebuild→Online，RAID1恢复Optimal；SEL重建起止记录齐全。',
26:'2026-10-20补测通过。直通盘按UGood擦除、临时GHS巡读的前置流程完成启动、运行及停止，操作后恢复。BMC截图和SEL 0x93/0x94记录成员盘Offline及恢复Online，原VD配置保持一致。',
27:'2026-10-20，7块成员盘逐一offline/online，RAID1降级及RAID0 VD Offline后均恢复Optimal，SEL成对记录。UG/JBOD/GHS不支持offline/online，按已确认范围记录；不扩大为全状态覆盖。',
28:'2026-10-21，限定RAID1的0:0 PPH9YBXP及RAID5的0:3 PPH9YENP，各一盘，共2/2。拔出后缺盘、降级，插回后手动恢复成员并重建，最终Online/Optimal；CLI、BMC、SEL及现场照片留证。不代表全部盘位或UG/JBOD覆盖。',
29:'主用例表记录PASS。BIOS Setup不支持JBOD及UGood设置offline，按主表备注保留适用范围。',
30:'2026-10-21，host85。按已确认口径，HII无法显示10i时用OS ps3cli替代状态检查。槽位1 Online成员拔插后经set good force及foreign import恢复成员，重建已触发并有SEL ID89；槽位2插回自动恢复JBOD。覆盖Online/JBOD；UGood/Offline未遍历。该轮最后记录仍为重建中，本报告不声称已完成全部重建。',
31:'2026-10-20，BMC Web逐一完成7块成员盘带外离线及上线，SEL成对留证；RAID0末盘经in-band online force恢复。按已确认的带外操作范围记录PASS，现场恢复双VD Optimal及GHS。',
32:'限定2026-10-21成功的RAID1轮次。全局热备自动接管，约121秒重建完成，VD0 Optimal，成员Online。BMC及卡事件记录降级，按已确认口径替代独立降级SEL；不扩展至其他RAID级。',
33:'限定2026-10-21成功的RAID1轮次。16:26:05–16:28:05自动回拷完成，约120秒；目标盘Online、原热备恢复GHS。网页、SEL及CLI相互印证；BMC盘页面需重启后刷新。',
34:'限定2026-10-21成功的RAID1换盘轮次，自动重建无需手动启动。16:46:35–16:48:37完成，约122秒；VD0 Optimal，65:13及65:5 Online；CLI、BMC网页及SEL留证。',
37:'2026-10-21，两张独立物理卡跨主机对照。卡A为host176的3260-10i，BBU-C01 Optimal；卡B为host85的3260-10i，控制器正常，环境检查通过。',
38:'2026-10-21，16 GiB跨卡完整验证。WB、pdcache Off、AutoBGI Off。卡B导入后的in_2与out_2 MD5不同；卡A掉电至少30秒后，in_1与out_1 MD5一致，均为8b4ca4e856e34d537cc31b600392bc3e。B端out_2为9cebb159489453e08965a086fcd4efd3。两盘归位并重建至Optimal，刷新周期恢复4秒，现场配置恢复。',
39:'2026-10-21，host176。VD11及JBOD 65:15均完成on/off/on、查询和重启排序验证，各3/3。VD的sg10变为sg1；JBOD SN 69HV1E3E重启后为/dev/sdb、sg1，卡下SG ID最小；系统盘保持/dev/sda、sg0。',
40:'2026-10-15，host85。插回后经set good显露foreign，CLI导入成功，原RAID1恢复Optimal，两成员Online。',
41:'2026-10-15，巡读启动及进度查询成功，完成轮数由2增加至3，事件0x00002758记录Patrol Read completed。',
42:'2026-10-15，一致性校验启动及进度查询成功，事件0x00002756记录Consistency Check done。',
43:'2026-10-15，不带full执行快速初始化，启动及进度查询成功；事件0x00002751记录Initialization completed。',
44:'无法手动标记PFA，主用例表为NA。',
45:'2026-10-15，events、termlog、smartlog、snapshot及phyerror可正常收集，原生导出文件已保留。',
46:'主用例表记录PASS；按原表保留OS兼容性结论，本目录未找到单独命名的本项证据，未另附结果包。',
54:'主用例表记录PASS。采用2026-10-14 host176四VD并发中的RAID1测试原始fio数据，覆盖24个测试点；附件保留原生JSON，不附智能体生成的性能判定文件。',
55:'主用例表记录PASS。采用同轮RAID5测试原始fio数据，覆盖24个测试点。',
56:'主用例表记录PASS。采用同轮RAID10测试原始fio数据，覆盖24个测试点。',
58:'按主表及已确认的RAID卡相关验收口径记录PASS。10i RAID轮次原始循环记录覆盖至少500次；附件收录原生磁盘、SMART及BMC检查成功证据。',
59:'按主表及已确认的RAID卡相关验收口径记录PASS。10i RAID轮次原始循环记录覆盖至少500次；附件收录本卡对应证据，不混入18i轮次。',
60:'按主表及已确认的RAID卡相关验收口径记录PASS。10i RAID轮次原始循环记录覆盖至少500次，附件收录磁盘、SMART及BMC检查成功证据。与RAID卡无关的软件报错不计入本项失败。',
61:'本项目范围排除，主用例表为NA。',62:'本项目范围排除，主用例表为NA。',
63:'Manufacturer字段值为Linkdata。按实际物理卡数量表述，不将两个控制器功能计作两张卡。',
64:'SerialNumber字段值为P02010060AS14347。',65:'Model为RAID_ROC3250，CardModel为3260-10i 4G。',
66:'FirmwareVersion为2.7.0.22。',67:'Volumes[].Name对应LogicalDrive0–3。',68:'StorageControllers[].Name可查询，原始响应保留控制器功能名称。',
69:'CapacityBytes原值为47998407016448、23999203508224、71997610524672、47998407016448，单位字节。',
70:r'2026-10-14复测字段有值，原值为\u0014BU-C01；首字符为U+0014控制字符，存在格式异常，State=Enabled。按主用例表判定保留PASS，并保留原始响应。',
71:'CapacitanceStatus.Health=OK，State=Enabled。',72:'控制器及四个逻辑卷Health=OK。'}
para('MH221-5T 灵达3260-10i新固件测试报告','title')
para('报告日期 2026年10月22日    版本 V1.0')
para('本报告依据SAS卡RAID卡测试用例V1.0_20260624.xlsx编写，参照既有测试报告的项目、预期结果、测试结果及附件组织方式。主用例表共71条测试内容：58条P、0条F、8条NA、5条未填写；适用63条，主表通过58/63（92.1%）。本次为既有测试记录整理，未重新执行测试；结论适用于各项注明的目标、轮次及已确认口径。')
para('结果附件仅收录成功操作的原始命令回显、原生工具数据、页面截图及现场照片；不收录智能体生成的结果判定、验收审计或状态汇总文件。未填写项目保持未填写，不据此补判PASS。')
para('零 测试配置','h1')
table([['对象','描述','数量或范围','版本或标识'],['平台','MH221-5T 测试项目','2台','ctyunos 23.01 3'],['主测卡A','灵达3260-10i 4G','1张','P02010060AS14347'],['对照卡B','灵达3260-10i 4G','1张','P02010060AS19382'],['固件及驱动','FW / ps3stor','各轮记录','2.7.0.22 / 2.9.0.13'],['主测硬盘','WUH722424ALE604 24TB','各项成员','LVGAWHA2'],['对照硬盘','WUH722020CLE604 20TB','各项成员','以原始查询为准'],['电容','BBU-C01','卡A配置','Optimal']])
para('主机176：10.8.149.176，系统SN QMR805KC0006A；主机85：10.8.149.85，系统SN 202511261。配置为原测试轮次的记录，不代表报告日期的在线状态。单张10i物理卡可被工具识别为两个控制器功能，原始工具响应保持原文。')
rels=E.fromstring(parts['word/_rels/document.xml.rels'])
for rel in list(rels):
 if rel.get('Type','').endswith(('/image','/oleObject')):rels.remove(rel)
types=E.fromstring(parts['[Content_Types].xml']);newparts={};oleparas=[]
with ZipFile(O/'attachments.docx') as az:
 ar=E.fromstring(az.read('word/_rels/document.xml.rels'));amap={x.get('Id'):x for x in ar};ab=E.fromstring(az.read('word/document.xml')).find(q('body'))
 for p in ab:
  if p.find('.//'+q('object')) is None:continue
  cp=deepcopy(p)
  for el in cp.iter():
   old=el.get('{'+RR+'}id')
   if not old:continue
   rel=amap[old];tar=rel.get('Target');data=az.read('word/'+tar);ext=Path(tar).suffix
   rid='rIdEvidence'+str(len(newparts)+1);newtar=('embeddings/' if rel.get('Type').endswith('/oleObject') else 'media/')+'evidence'+str(len(newparts)+1)+ext
   newparts['word/'+newtar]=data;el.set('{'+RR+'}id',rid)
   nr=E.SubElement(rels,'{'+PK+'}Relationship');nr.set('Id',rid);nr.set('Type',rel.get('Type'));nr.set('Target',newtar)
  # Compact attachment paragraph, keep icon with preceding title.
  pp=cp.find(q('pPr'))
  if pp is None:pp=E.Element(q('pPr'));cp.insert(0,pp)
  sp=E.SubElement(pp,q('spacing'));sp.set(q('before'),'40');sp.set(q('after'),'100')
  oleparas.append(cp)
 at=E.fromstring(az.read('[Content_Types].xml'))
 for el in at:
  if E.QName(el).localname=='Default' and not any(x.get('Extension')==el.get('Extension') for x in types):types.append(deepcopy(el))
packages=sorted((D/'测试结果附件').glob('*.zip'));assert len(packages)==len(oleparas)
olemap={p.name:el for p,el in zip(packages,oleparas)}
mapping=[]
for k,gr in groups.items():
 para(k+' '+gr['name'].strip(),'h1')
 for ix,x in enumerate(gr['rows'],1):
  row=x['row'];v=x['values'];name=v[2] or ''
  if int(k)==22:
   name=('SSD' if row<=51 else 'HDD')+' '+str(v[3]).replace('1、','').replace('2、','').replace('3、','').replace('4、','').replace('5、','').strip()
  para(f'{k}.{ix} {name}','h2');status={'P':'PASS','F':'FAIL','NA':'N/A'}.get(v[6],'未填写')
  para('测试结果：'+status,'result',color='2E7D32' if status=='PASS' else '666666')
  expected=str(v[4] or '').strip()
  if expected:para('预期结果：'+expected)
  note=notes.get(row)
  if note:para('测试说明：'+note)
  elif v[6]=='NA':para('测试说明：本项主用例表为NA，未纳入适用项统计。')
  elif not v[6]:para('测试说明：主用例表本项结果未填写，本报告保留原状态，未附成功结果证明。')
  mapping.append({'row':row,'project':k,'name':name,'result':status,'package':gr.get('package') if v[6]=='P' else None})
 if gr.get('package'):
  para('附件 '+gr['package'],'attachment');body.append(deepcopy(olemap[gr['package']]))
  para(f'附件内容：{gr["count"]}个原始证据文件。压缩包内目录对应原测试项目及轮次。')
 elif any(x['values'][6]=='P' for x in gr['rows']):para('附件说明：本项保留主用例表结论，未附独立成功证据包。')
appendix=para('附录 结果与附件说明','h1');E.SubElement(appendix.find(q('pPr')),q('pageBreakBefore'))
para('源用例表第35、36、52、53、57行未填写，分别为系统下带IO重建、存储控制器下重建、HDD满盘直通性能、HDD满盘RAID0性能及48小时压力测试。报告未将这些项目并入PASS统计，也未将其现有阶段数据作为成功证明附件。')
para('成功证明为按用户要求筛选的交付子集，不代表全部历史记录；原始失败记录、未验收数据和历史资料仍保留在源目录。稳定性附件采用10i对应原生磁盘、SMART和BMC证据；无关软件报错按已确认的RAID卡相关口径处理。未对原始证据正文增删或改写。')
para('用例来源：SAS卡RAID卡测试用例V1.0_20260624.xlsx，工作表RAID卡测试用例，第2至72行。报告与附件可对照原表编号及子项核查。原表和旧参考报告均未修改。')
body.append(sect)
parts['word/document.xml']=E.tostring(root,xml_declaration=True,encoding='UTF-8',standalone=True);parts['word/_rels/document.xml.rels']=E.tostring(rels,xml_declaration=True,encoding='UTF-8',standalone=True);parts['[Content_Types].xml']=E.tostring(types,xml_declaration=True,encoding='UTF-8',standalone=True)
if 'docProps/core.xml' in parts:
 c=E.fromstring(parts['docProps/core.xml']);dn={'dc':'http://purl.org/dc/elements/1.1/','cp':'http://schemas.openxmlformats.org/package/2006/metadata/core-properties'}
 for el in c:
  nm=E.QName(el).localname
  if nm=='title':el.text='MH221-5T 灵达3260-10i新固件测试报告'
  elif nm in ['creator','lastModifiedBy']:el.text=''
 parts['docProps/core.xml']=E.tostring(c,xml_declaration=True,encoding='UTF-8',standalone=True)
output=D/'MH221-5T_灵达3260-10i新固件测试报告_V1.0.docx'
with ZipFile(output,'w',ZIP_DEFLATED,compresslevel=6) as z:
 for n,b in {**parts,**newparts}.items():z.writestr(n,b)
(O/'report_mapping.json').write_text(json.dumps(mapping,ensure_ascii=False,indent=2),encoding='utf-8')
assert len(mapping)==71
print('REPORT',output,output.stat().st_size,'CASES',len(mapping),'ATTACHMENTS',len(olemap))
