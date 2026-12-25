from pathlib import Path
import json,hashlib
p=Path(__file__).parent
x={'任务':'硬盘FW升级、降级按同版本刷新口径各3次，并更新原Excel','状态':'已完成','目标':'10.8.149.176 / QMR805KC0006A /c1/e65/s6 /66JP6XEL','结果':'6/6 PASS；升级3/3，降级3/3；实际LVGAWHA2不变','日志':'逐轮及完整时窗dmesg/messages无报错，BMC审计和SEL无新增','SMART':'相关属性原始错误计数未增加；media/other/predictive=0','最终配置':'控制器Optimal，12盘UGood、0 VD，系统盘及挂载不变','Excel':'G12/G13=P，H12/H13注明同版本刷新，4/4回读验证，其他内容格式不变','工作簿SHA256':hashlib.sha256(Path('SAS卡RAID卡测试用例V1.0_20260624.xlsx').read_bytes()).hexdigest()}
(p/'当前阶段.json').write_text(json.dumps(x,ensure_ascii=False,indent=2),encoding='utf-8')
files=[p/n for n in ['测试记录.md','RESULTS.json','review.json','bmc_review.json','whole_window_review.json','whole_window_dmesg.txt','whole_window_messages.txt','当前阶段.json','校验结果.json']]
for name in ['raw','bmc_before','bmc_after']:files.extend(f for f in (p/name).rglob('*') if f.is_file())
(p/'SHA256SUMS.txt').write_text('\n'.join(hashlib.sha256(f.read_bytes()).hexdigest()+'  '+f.relative_to(p).as_posix() for f in files)+'\n',encoding='utf-8')
print('CHECKPOINT_AND_HASHES_SAVED')
