from pathlib import Path
import shutil,json,hashlib,datetime,zipfile
p=Path(__file__).parent;case=Path('6、驱动测试/存储控制器驱动卸载加载测试');history=p/'历史证据_20261013';history.mkdir(exist_ok=True)
# Preserve prior authoritative reports and archive without changing their contents.
for name in ['RESULT.md','RESULTS.json','SHA256SUMS']:
 src=case/name
 if src.exists() and not (history/name).exists():shutil.copy2(src,history/name)
old=(p/'测试记录.md').read_text(encoding='utf-8')
old=old.replace('当前全 UGood 配置轮次：PASS。整项收口等待确认是否覆盖原四 VD 配置。','用例判定：PASS。按用例要求完成驱动卸载、加载和系统/BMC/SEL日志检查。')
old='\n'.join(l for l in old.splitlines() if not l.startswith('原2026-10-13'))+'\n'
(p/'测试记录.md').write_text(old,encoding='utf-8')
new=case/'20261022_host176_UGood';new.mkdir(exist_ok=True)
shutil.copytree(p/'raw',new/'原始证据',dirs_exist_ok=True)
for sub in ['bmc_before','bmc_after']:shutil.copytree(p/sub,new/sub,dirs_exist_ok=True)
shutil.copy2(p/'log_review.json',new/'log_review.json')
shutil.copy2(p/'测试记录.md',new/'测试记录.md')
(case/'RESULT.md').write_text(old.replace('证据：raw/三个阶段快照','证据：20261022_host176_UGood/原始证据/三个阶段快照'),encoding='utf-8')
result={'用例':'存储控制器驱动卸载加载测试','结果':'PASS','日期':'2026-10-22','机器':'10.8.149.176','系统SN':'QMR805KC0006A','配置':'12盘UGood，0 VD','驱动版本':'2.9.0.13','卸载退出码':0,'加载退出码':0,'系统日志相关故障事件':0,'BMC审计新增':0,'SEL新增':0,'配置与参数恢复':True,'证据目录':'20261022_host176_UGood'}
(case/'RESULTS.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
checkpoint={'目标':'按用例验收驱动卸载加载并将PASS写回原Excel','用户确认':'按用例范围，不增加四VD场景，正式结果仅保留本次PASS','已完成':'全UGood真实卸载加载；OS/BMC/SEL日志核验；PASS正式记录；Excel两单元格修改已校验','未完成':'原Excel被占用，待用户保存关闭后写入并复核','更新单元格':['G14','H14'],'最终机器配置':'12盘UGood，0 VD，驱动已恢复','Excel状态':'尚未写入原表，不得声称完成'}
(p/'当前阶段.json').write_text(json.dumps(checkpoint,ensure_ascii=False,indent=2),encoding='utf-8')
print('PASS_REPORT_SAVED; ORIGINAL_EVIDENCE_PRESERVED; WORKBOOK_WRITE_PENDING')
