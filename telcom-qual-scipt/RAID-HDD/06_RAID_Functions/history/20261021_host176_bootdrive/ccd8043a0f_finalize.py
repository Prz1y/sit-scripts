from pathlib import Path
import shutil,hashlib,json,re
root=Path(__file__).resolve().parent
case=Path.cwd()/'14、bootdrive硬盘定序'/'bootdrive硬盘定序'/'20261021_host176_VD11'
case.mkdir(parents=True,exist_ok=True)
raw=case/'原始证据';raw.mkdir(exist_ok=True)
for name in ['precheck.txt','target.txt','set_pd.txt','set_vd.txt','reboot_once.txt','postcheck.txt','bmc_system.json','bmc_chassis_power_status.txt','bmc_chassis_bootparam_get_5.txt','bmc_sel_elist.txt']:
    shutil.copy2(root/name,raw/name)
shutil.copytree(root/'raw',raw/'remote',dirs_exist_ok=True)
text=(root/'postcheck.txt').read_text()
assert 'PASS: VD11 is first among all 11 controller block devices' in text
rows=json.loads((root/'raw/mapping_after.json').read_text())
assert [r for r in rows if r['sg']=='sg1'][0]['blocks']==['sdb']
assert len(re.findall(r'\|\d+/\d+\s*\|RAID[01]\s*\|Optl', (root/'raw/vds_after.txt').read_text()))==11
assert len(re.findall(r'\|65:\d+\s*\|\d+\s*\|Online', (root/'raw/pds_after.txt').read_text()))==12
report='''# bootdrive 硬盘定序测试记录

- 测试日期：2026-10-21（Asia/Shanghai）。执行窗口：15:26:27–15:33:47。
- 结论：**VD 场景 PASS，3/3 项验收满足**。JBOD 物理盘场景未覆盖，不把成员盘命令拒绝判为产品故障。
- 主机：10.8.149.176；系统序列号：QMR805KC0006A。
- 众星微 10i 物理卡 1 张，工具识别两个控制器，属于功能特性；被测控制器 /c1，PCI 0000:41:00.1，卡序列号 P02010060AS14347。
- 工具/驱动：2.9.0.13；控制器 FW/BIOS：2.7.0.22；内核：5.10.0-136.12.0.90.ctl3.x86_64。
- 实机拓扑：12 块 WUH722424ALE604 HDD，65:4–65:15；11 个 VD（VD0 为两盘 RAID1，其余 10 个为单盘 RAID0）。
- 被测目标：/c1/v11，RAID0，21.827 TB；成员 65:15，SN 69HV1E3E，NAA 221e0001556feb99。

## 前置检查

已核对主机、卡序列号、成员槽位、系统盘和挂载。独立系统盘为 /dev/sda，SN VDF25020800A002642，根文件系统 /dev/mapper/ctyunos-root。被测 VD 无挂载。未发现 fio/dd 等活动 I/O；INIT/BGI/CC/rebuild 均 Not in Progress，巡读 Stopped。目标盘 Media Error Count=4446 为测试前已有值，本轮未执行介质读写测试，不对此作新增错误或介质健康判定。

## 命令与结果

1. 按提供的物理盘命令执行：

```bash
ps3cli /c1 /e65 /s15 set bootdrive=on
```

返回 `Status = Failure`、`1050022b Drive is not a JBOD`。目标为 Online RAID 成员，物理盘 bootdrive 接口要求 JBOD。保留此原始结果，未删除 VD 或改变磁盘状态。依据用例允许的“盘/VD”对象，转用工具帮助明确支持的 VD 接口完成验证。

2. 执行 VD 开关和查询：

```bash
ps3cli /c1 /v11 set bootdrive=on
ps3cli /c1 show bootdrive
ps3cli /c1 /v11 set bootdrive=off
ps3cli /c1 show bootdrive
ps3cli /c1 /v11 set bootdrive=on
ps3cli /c1 show bootdrive
```

三次设置均 Success；查询依次为 `VD:11`、`No Boot Drive`、`VD:11`。设置输出提示 `Please reboot the system for the changes to take effect`。

3. 15:28:06 执行一次 `systemctl reboot`。15:33:47 SSH 检查成功，boot ID 从 `3cfad726-f0d8-452d-aadd-25382640cd7d` 变为 `1fcf2bca-4423-4b86-a94a-a4f77161c46d`。期间 SSH 拒绝或超时，未重复重启。BMC 序列号匹配，电源 On；其 SEL 时间按原始输出保存，未将其与 OS 时间直接等同。

## 验收

| 验收项 | 原始证据与测量 | 判定 |
| --- | --- | --- |
| 能够设置引导盘 | VD11 on/off/on 三次 Success | PASS |
| 查询与设置一致 | VD:11 → No Boot Drive → VD:11，重启后仍 VD:11 | PASS |
| 重启后卡下最先上报、SG ID 最靠前 | 同一 NAA 的 VD11 由 /dev/sdk、sg10、9:1:373:0 变为 /dev/sdb、sg1、9:0:373:0；PCI 路径绑定 /c1；卡下 11 个块设备 SG ID 为 1–11，目标为最小值 1 | PASS |

系统盘仍为 /dev/sda /dev/sg0；验收比较范围为 RAID 卡下设备。重启后 11/11 VD Optimal，12/12 PD Online。自动断言核对目标 NAA、查询值、VD 数量、PCI 归属及目标 SG ID 最小，输出：

```text
PASS: VD11 is first among all 11 controller block devices
```

## 最终状态与范围

保留 `/c1/v11` 为 BootDrive，查询 `VD:11`。本轮已重启生效，磁盘名称发生变化，后续测试必须重新绑定 VD/NAA，不得沿用旧盘符。

本轮完成现有阵列下的 VD 场景；未验证 JBOD 物理盘设置及其重启定序。该场景需要独立 JBOD 前置条件，当前记录不将其标记 PASS。未修改工作簿，以此测试记录和原始证据为本轮交付。

## 证据索引

- `原始证据/precheck.txt`：主机、卡、拓扑、挂载和任务基线。
- `原始证据/target.txt`：目标盘 SN、VD 归属、工具帮助。
- `原始证据/set_pd.txt`：物理盘命令的 JBOD 前置条件拒绝。
- `原始证据/set_vd.txt`：VD on/off/on 和查询、重启前设备信息。
- `原始证据/reboot_once.txt`：一次性重启门禁与请求时间。
- `原始证据/postcheck.txt`：重启后查询、完整 SG 映射、自动验收。
- `原始证据/remote/kernel_mapping_after.txt`：本次启动的内核磁盘枚举日志。
- `原始证据/remote/mapping_after.json`：SG/PCI/HCTL/块设备结构化映射。
- `SHA256SUMS.txt`：证据文件完整性清单。
'''
(case/'测试记录.md').write_text(report,encoding='utf-8')
manifest=[]
for p in sorted(case.rglob('*')):
    if p.is_file() and p.name!='SHA256SUMS.txt':manifest.append(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(case).as_posix())
(case/'SHA256SUMS.txt').write_text('\n'.join(manifest)+'\n',encoding='utf-8')
print('REPORT='+str(case/'测试记录.md'));print('VERIFIED_FILES='+str(len(manifest)))
