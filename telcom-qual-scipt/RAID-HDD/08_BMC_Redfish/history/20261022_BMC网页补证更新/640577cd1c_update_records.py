from pathlib import Path
import json,re,shutil,hashlib
root=Path.cwd();e=root/'outputs/20261021_BMC网页补证';work=root/'outputs/20261022_BMC网页补证更新'
controllers=json.loads((e/'控制器网页事件原文.json').read_text(encoding='utf-8'))['rows']
sel1=json.loads((e/'SEL网页_第1页原文.json').read_text(encoding='utf-8'))['rows']
sel2=json.loads((e/'SEL网页_第2页原文.json').read_text(encoding='utf-8'))['rows']
def norm(s):return re.sub(r'\s+',' ',s).strip()
def pick(rows,ids):
 out=[norm(s) for s in rows if re.match(r'^(?:'+ '|'.join(map(str,ids))+r')\s',norm(s))]
 assert len(out)==len(ids),(ids,len(out))
 return out
cases={
 'GHS':{'controller':pick(controllers,[36309,36317,36316,36324,36322,36321]),'sel':pick(sel2,[158,160,161])},
 'Copyback':{'controller':pick(controllers,[36336,36335,36342,36340,36338]),'sel':pick(sel2,[164,168,169])},
 'RAID1无IO重建':{'controller':pick(controllers,[36366,36365,36396,36394,36401,36399,36398]),'sel':pick(sel1,[174,188,192,193])}}
(e/'三轮目标事件索引.json').write_text(json.dumps(cases,ensure_ascii=False,indent=2),encoding='utf-8')
report='''# RAID1 测试 BMC 网页补证

补证日期：2026-10-21至2026-10-22。历史测试日期：2026-10-21。

主机10.8.149.176，BMC https://10.8.149.6/，系统SN QMR805KC0006A。存储页选择3260-10i 4G(21527)，卡SN P02010060AS14347，SAS地址5249d2a30001f4f0；页面显示12块物理盘。

通过用户Chrome中的实际BMC页面读取并截图，未重建阵列、未重新拔插、未修改服务器配置。当前全盘UGood不用于冒充历史GHS或重建瞬时状态。

## 补齐的历史网页证据

| 项目 | 存储控制器事件网页 | 系统日志网页 | 本次结论 |
| --- | --- | --- | --- |
| Global Hot Spare，RAID1 | 36309创建全局热备；36316降级；36317自动重建；36324/36322完成；36321 Optimal | 158掉盘；160于16:17:54重建开始；161于16:19:55完成 | 自动接管、降级和重建完成的网页历史证据已补齐；独立RAID降级SEL未发现，整项仍Pending |
| Copyback，RAID1 | 36336替换盘插入；36335自动Moveback；36342完成；36338目标Online；36340热备恢复 | 164插盘；168于16:26:05开始；169于16:28:05完成 | 自动回拷和热备恢复的网页历史证据已补齐；既有物理盘Status.Absent/Critical显示差异尚未闭环，整项仍Pending |
| 系统下无IO重建，RAID1成功轮次 | 36366掉盘；36365降级；36396替换盘插入；36394自动重建；36401/36399完成；36398 Optimal | 174掉盘；188插盘；192于16:46:35开始；193于16:48:37完成 | RAID1限定范围PASS，CLI、网页历史事件和SEL相互印证 |

控制器网页时间为08时，系统日志对应16时，控制器时间比系统日志早约8小时。保留两类原始时间，不把控制器日志称作SEL。

## 截图

- GHS_自动重建开始.png：同一画面可见创建GHS、降级、自动重建和完成/Optimal。
- Copyback_自动回拷与完成.png：自动Moveback、完成、替换盘Online、热备恢复。
- RAID1无IO_自动重建完成.png：成功轮次的替换盘插入、自动重建和完成/Optimal。
- SEL网页_GHS与Copyback起止.png：GHS及Copyback的插拔、重建开始和完成。
- SEL网页_无IO重建起止.png：无IO重建成功轮次对应的系统日志。

## 证据边界

网页历史记录已经补齐上述事件链，但没有重现当时物理盘详情页的瞬时状态，不能凭历史事件抹去先前保存的显示矛盾。GHS的独立降级SEL、Copyback物理盘显示差异均明确保留。仅覆盖已成功的RAID1轮次，不将带IO未验收或BIOS/HII未执行的项目记作PASS。

三轮目标事件索引.json仅列本次RAID1目标事件；原始JSON及截图保留网页上下文，正文不引入其他测试事件。
'''
(e/'网页补证说明.md').write_text(report,encoding='utf-8')
paths=[root/'11、Global Hot Spare&Copyback功能测试/Global Hot Spare功能测试/20261021_host176_RAID1/测试记录.md',root/'11、Global Hot Spare&Copyback功能测试/Copyback功能测试/20261021_host176_RAID1/测试记录.md',root/'12、重建功能测试/系统下重建功能测试/20261021_host176_RAID1/测试记录.md',root/'12、重建功能测试/系统下重建功能测试/20261021_host176_RAID1/阶段记录.md']
backup=work/'记录更新前备份';backup.mkdir(exist_ok=True)
for i,p in enumerate(paths):
 shutil.copy2(p,backup/(str(i)+'_'+p.name))
 s=p.read_text(encoding='utf-8')
 if i==0:
  s=s.replace('尚缺 BMC web 实际显示证据；','已补BMC网页历史事件证据；')
  s=s.replace('浏览器桥读取现有Chrome BMC页两次超时；内置浏览器打开BMC报ERR_CERT_AUTHORITY_INVALID，未绕过证书提示。Redfish已获取，网页显示待补。','BMC网页补证已通过用户Chrome完成，详见下述索引。')
  extra='已核对网页事件36309、36316、36317、36324、36322、36321及系统日志158/160/161。独立命名的RAID降级SEL仍未发现，功能PASS，完整验收Pending。'
  shots=['GHS_自动重建开始.png','SEL网页_GHS与Copyback起止.png']
 elif i==1:
  s=s.replace('待补BMC web显示并核实BMC物理盘状态不一致。','网页历史事件已补齐，BMC物理盘显示差异仍待核实。')
  s=s.replace('浏览器桥超时且内置浏览器遇证书错误，未绕过，BMC web显示证据仍待补。','本次网页历史事件补证已完成，不再列为缺少网页截图。')
  extra='已核对网页事件36336、36335、36342、36338、36340及系统日志164/168/169。回拷及热备恢复历史网页证据齐全；既有物理盘状态显示差异未重现闭环，完整验收Pending。'
  shots=['Copyback_自动回拷与完成.png','SEL网页_GHS与Copyback起止.png']
 else:
  s=s.replace('**RAID1 自动重建功能 PASS。**','**PASS，限定本轮RAID1。**')
  s=s.replace('## 验收待补\n\nBMC web页面显示尚未验证。已完成的功能结果与待补项分开记录。','## 网页验收\n\nBMC存储控制器历史事件及系统日志网页已经核对并留存截图，与CLI成功结果一致。')
  extra='已核对成功轮次网页事件36366、36365、36396、36394、36401、36399、36398及系统日志174/188/192/193。限定本轮RAID1判定PASS。'
  shots=['RAID1无IO_自动重建完成.png','SEL网页_无IO重建起止.png']
 if '## BMC网页补证（2026-10-22）' not in s:
  s+='\n## BMC网页补证（2026-10-22）\n\n'+extra+'\n\n截图位于本记录目录的BMC网页补证子目录；完整索引见outputs/20261021_BMC网页补证/网页补证说明.md。\n'
 p.write_text(s,encoding='utf-8')
 dest=p.parent/'BMC网页补证';dest.mkdir(exist_ok=True)
 for shot in shots:shutil.copy2(e/shot,dest/shot)
for p in [e/'网页补证说明.md']+paths:
 assert '误拔' not in p.read_text(encoding='utf-8')
manifest=[]
for p in sorted(e.iterdir()):
 if p.is_file() and p.name!='SHA256SUMS.txt':manifest.append(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name)
(e/'SHA256SUMS.txt').write_text('\n'.join(manifest)+'\n',encoding='utf-8')
print('WEB_EVIDENCE_INDEX_VERIFIED=3/3; SCREENSHOTS=5; REPORTS_UPDATED=4')
