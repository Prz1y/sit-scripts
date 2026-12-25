from pathlib import Path
import json,hashlib
p=Path(__file__).parent;r=p/'raw'
start=(r/'unload_start.txt').read_text().strip();load=(r/'load_start.txt').read_text().strip();end=(r/'end.txt').read_text().strip()
checks=json.loads((r/'state_criteria.json').read_text());assert all(checks.values())
assert (r/'unload_exit.txt').read_text().strip()=='0' and (r/'load_exit.txt').read_text().strip()=='0'
review=json.loads((p/'log_review.json').read_text())
assert not review['unload_dmesg']['candidates'] and not review['unload_messages']['candidates']
assert not any(v['new'] for k,v in review.items() if k.endswith('Entries.json'))
text=f'''# 存储控制器驱动卸载加载复测

观察日期：2026-10-22。机器：10.8.149.176，SN QMR805KC0006A。

当前全 UGood 配置轮次：PASS。整项收口等待确认是否覆盖原四 VD 配置。

- 配置：一张3260-10i 4G，两个PCI功能0000:41:00.0/0000:41:00.1；驱动ps3stor 2.9.0.13；12块盘全部UGood，VD=0。
- 命令：`rmmod ps3stor`，随后`insmod`加载校验备份的原始模块及原参数。两个退出码均为0。
- 卸载开始：{start}；加载开始：{load}；采集完成：{end}。
- 卸载后模块不存在、两个PCI功能均解绑；加载后版本正确，两个PCI功能均恢复绑定，控制器Optimal。
- 卸载阶段dmesg新增8行、messages新增8行，无error/fail/warning故障事件。
- 加载阶段dmesg新增28行、messages新增22行；关键词命中仅ioTimeOut/cancelTimeOut/isotoneTimeOut配置数值，并非发生超时。
- journal优先级4的25条驱动信息逐条核对，为正常remove/probe/init/scan、初始化配置及ret:0生命周期信息，沿用原记录判定口径，不计故障warning。原文见log_review.json。
- BMC Redfish审计日志48条前后相同；BMC SEL 223条前后相同；本地ipmitool SEL也逐字一致。无新增相关异常。
- 系统boot_id不变、独立SATA系统盘及根挂载正常；12盘UGood、0 VD、全部驱动参数前后一致。

原2026-10-13有4个VD时，直接卸载产生4次Synchronize Cache(10) failed / DID_NO_CONNECT，原始失败证据保留。当前没有VD的结果不证明原场景已修复，不据此覆盖原FAIL结论。

证据：raw/三个阶段快照、原始journal时窗、命令退出码、state_criteria.json；bmc_before/与bmc_after/完整Redfish响应；log_review.json日志增量及逐条候选记录。
'''
(p/'测试记录.md').write_text(text,encoding='utf-8')
lines=[]
for f in sorted(p.rglob('*')):
 if f.is_file() and f.name!='SHA256SUMS.txt':lines.append(hashlib.sha256(f.read_bytes()).hexdigest()+'  '+f.relative_to(p).as_posix())
(p/'SHA256SUMS.txt').write_text('\n'.join(lines)+'\n',encoding='utf-8')
print('RECORD_AND_HASHES_SAVED; STATE_CHECKS='+str(len(checks)))
