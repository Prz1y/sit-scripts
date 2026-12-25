from pathlib import Path
import json,hashlib,shutil,datetime,re,difflib
p=Path(__file__).parent;r=p/'raw';reviews=json.loads((p/'review.json').read_text(encoding='utf-8'))
assert len(reviews)==6 and (r/'exit.txt').read_text().strip()=='0'
for x in reviews:
 assert all(x['checks'].values()),x['round']
 assert not any(v['candidates'] for v in x['logs'].values()),x['round']
window={}
for name in ['dmesg','messages']:
 a=(r/'upgrade01/before'/(name+'.txt')).read_text().splitlines();b=(r/'downgrade03/after'/(name+'.txt')).read_text().splitlines()
 added=[l[2:] for l in difflib.ndiff(a,b) if l.startswith('+ ')]
 candidates=[l for l in added if re.search(r'error|fail|warn|timeout|fault|panic|oops|BUG:',l,re.I)]
 assert not candidates,(name,candidates)
 window[name]={'new_lines':len(added),'error_candidates':candidates}
 (p/('whole_window_'+name+'.txt')).write_text('\n'.join(added)+'\n',encoding='utf-8')
(p/'whole_window_review.json').write_text(json.dumps(window,ensure_ascii=False,indent=2),encoding='utf-8')
bmc={}
for f in (p/'bmc_before').glob('*Entries.json'):
 before=json.loads(f.read_text())['Members'];after=json.loads((p/'bmc_after'/f.name).read_text())['Members']
 added=[v for v in after if v not in before];assert not added,(f.name,added)
 bmc[f.name]={'before':len(before),'after':len(after),'added':added}
(p/'bmc_review.json').write_text(json.dumps(bmc,ensure_ascii=False,indent=2),encoding='utf-8')
case=Path('5、存硬盘FW升降级测试');history=p/'历史结果';history.mkdir(exist_ok=True)
if not (history/'RESULT.md').exists():shutil.copy2(case/'RESULT.md',history/'RESULT.md')
header='''# 硬盘固件刷新测试

结果：PASS。按用户确认口径，以同版本固件刷新验证FW升级、FW降级两项，各3/3次，共6/6次成功。实际固件版本始终为LVGAWHA2，本次未进行版本转换。

日期：2026-10-22；系统10.8.149.176，SN QMR805KC0006A。
目标盘：/c1/e65/s6，SN 66JP6XEL，WUH722424ALE604，UGood。
控制器：一张3260-10i 4G，卡SN P02010060AS14347；驱动/CLI 2.9.0.13，控制器FW 2.7.0.22。
固件：LVGAWHA2.fst，SHA256 c323af3784129a7ddf01616ac4003b967895cf627e2d06d647f782ac8478b560。

执行方法：`ps3cli /c1 /e65 /s6 download src=/root/disk_fw_hdparm954_20261013_1527/LVGAWHA2.fst mode=7`。

每次下载退出码为0、工具Status=Success，刷新后确认同SN、LVGAWHA2、UGood。逐次核验系统dmesg/messages无新增相关报错，IPMI SEL不变；SMART属性5/184/188/196/197/198/199原始错误计数不增加，介质/其他/预测故障计数均为0。历史SMART非零值按前后增量判定，未宣称全部原始计数为0。

BMC Redfish审计日志及SEL在整个测试时窗无新增记录。控制器Optimal；前后12盘UGood、0 VD；系统启动ID、系统盘及挂载保持一致。

| 用例 | 次数 | 开始时间 | 完成采集时间 | 结果 |
|---|---|---|---|---|
'''
for x in reviews:
 label='FW升级测试' if x['round'].startswith('upgrade') else 'FW降级测试'
 header+=f"| {label} | {int(x['round'][-2:])}/3 | {x['start']} | {x['end']} | PASS |\n"
header+='\nSMART与日志逐轮机器校验见review.json；BMC日志比较见bmc_review.json。原始证据按各轮目录保存。\n'
(p/'测试记录.md').write_text(header,encoding='utf-8');(case/'RESULT.md').write_text(header,encoding='utf-8')
for prefix,label in [('upgrade','FW升级测试'),('downgrade','FW降级测试')]:
 out=case/label/'20261022_host176_同版本';out.mkdir(parents=True,exist_ok=True)
 for x in reviews:
  if x['round'].startswith(prefix):shutil.copytree(r/x['round'],out/x['round'],dirs_exist_ok=True)
 for sub in ['bmc_before','bmc_after']:shutil.copytree(p/sub,out/sub,dirs_exist_ok=True)
 for name in ['review.json','bmc_review.json']:shutil.copy2(p/name,out/name)
 (out/'测试记录.md').write_text(header,encoding='utf-8')
 rows=[hashlib.sha256(f.read_bytes()).hexdigest()+'  '+f.relative_to(out).as_posix() for f in sorted(out.rglob('*')) if f.is_file() and f.name!='SHA256SUMS.txt']
 (out/'SHA256SUMS.txt').write_text('\n'.join(rows)+'\n',encoding='utf-8')
result={'FW升级测试':'PASS','FW降级测试':'PASS','每项成功次数':3,'总成功次数':6,'实际版本':'LVGAWHA2 -> LVGAWHA2','验收口径':'用户明确同版本刷新可接受','实际版本转换':False,'BMC':bmc,'rounds':reviews}
(p/'RESULTS.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
print('ALL_6_ROUNDS_AND_BMC_VERIFIED; REPORTS_SAVED')
