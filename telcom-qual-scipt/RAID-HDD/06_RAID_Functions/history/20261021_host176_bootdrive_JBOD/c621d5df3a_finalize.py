from pathlib import Path
import shutil,hashlib,json,re
root=Path(__file__).resolve().parent
case=Path.cwd()/'14、bootdrive硬盘定序'/'bootdrive硬盘定序'/'20261021_host176_JBOD'
case.mkdir(parents=True,exist_ok=True)
raw=case/'原始证据'; raw.mkdir(exist_ok=True)
s=(root/'postcheck.txt').read_text()
assert 'PASS: JBOD 65:15 SN=69HV1E3E is first among all 11 controller block devices' in s
for name in ['precheck.txt','prepare_jbod.txt','set_bootdrive.txt','reboot_once.txt','postcheck.txt','boot_poll.txt']:
    shutil.copy2(root/name,raw/name)
shutil.copytree(root/'raw',raw/'remote',dirs_exist_ok=True)
boot_before=(root/'raw/boot_id_before.txt').read_text().strip();boot_after=(root/'raw/boot_id_after.txt').read_text().strip()
assert boot_before!=boot_after
rows=json.loads((root/'raw/mapping_after.json').read_text());target=[r for r in rows if r['sg']=='sg1'][0]
assert target['blocks']==['sdb']
end=s.splitlines()[-1]
report=f'''# bootdrive 硬盘定序 JBOD 补测记录

结论：**PASS，3/3 项验收满足**。使用用户指定的物理盘命令，完成 JBOD 的开启、关闭、查询和一次重启后的 SG 顺序验证。

## 环境与范围

- 日期：2026-10-21，Asia/Shanghai；检查开始 15:39:46，重启请求 15:40:54，验证结束 {end}。
- 主机 10.8.149.176；系统序列号 QMR805KC0006A。
- 众星微 10i 物理卡 1 张，工具识别两个控制器，属于功能特性；被测 /c1、PCI 0000:41:00.1、卡 SN P02010060AS14347。
- FW/BIOS 2.7.0.22；CLI/驱动 2.9.0.13；内核 5.10.0-136.12.0.90.ctl3.x86_64。
- 被测物理盘 /c1/e65/s15，DID 18，WUH722424ALE604，SN 69HV1E3E，WWN 5000CCA415D9EE7E。
- 用户要求补测 JBOD。已在核对身份、单盘 VD 成员、无挂载/holder、无活动 I/O 和初始化/重建后，将该测试盘对应的 VD11 删除并转为 JBOD。其余 10 个 VD 未改动，独立系统盘 /dev/sda 不在操作范围。

## 前置配置

```bash
ps3cli /c1 /v11 set bootdrive=off
ps3cli /c1 /v11 del
ps3cli /c1 /e65 /s15 set jbod
```

均返回 Success，物理盘状态回读为 JBOD。转为 JBOD 后，原 VD11 已不存在，其原单盘 RAID0 数据不再作为有效 VD 保留。原 VD 测试记录保持历史证据，不表示该 VD 仍存在。

## 执行与验收

```bash
ps3cli /c1 /e65 /s15 set bootdrive=on
ps3cli /c1 show bootdrive
ps3cli /c1 /e65 /s15 set bootdrive=off
ps3cli /c1 show bootdrive
ps3cli /c1 /e65 /s15 set bootdrive=on
ps3cli /c1 show bootdrive
systemctl reboot
```

| 验收项 | 实测证据 | 判定 |
| --- | --- | --- |
| 能够设置引导盘 | 65:15 的 on/off/on 三次均 Success，ErrCd=0 | PASS |
| 查询与设置一致 | PD:65_15 → No Boot Drive → PD:65_15，重启后仍 PD:65_15 | PASS |
| 重启后为卡下第一个上报的磁盘、SG ID 最靠前 | 使用 SN 69HV1E3E、WWN 0x5000cca415d9ee7e 和 PCI 0000:41:00.1 绑定目标；重启后 /dev/sdb /dev/sg1，HCTL {target['hctl']}；卡下全部 11 个块设备中 SG ID=1 最小 | PASS |

重启前 JBOD 映射为 /dev/sdb /dev/sg1，HCTL 9:2:11:0；该 SG 编号由在线删除 VD 后分配。验收依据为重启后全量枚举及目标身份，并非仅凭前后盘符变化。

重启证据：boot ID 从 `{boot_before}` 变为 `{boot_after}`。自动断言核对 bootdrive、SN/WWN、PCI 归属、SG 最小值、VD/PD 数量与状态，输出：

```text
PASS: JBOD 65:15 SN=69HV1E3E is first among all 11 controller block devices
```

## 最终状态

- 65:15 保留为 JBOD，并作为 BootDrive（PD:65_15），已重启生效。
- 卡下 12 块物理盘：11 块 Online、1 块 JBOD；10/10 个剩余 VD 全部 Optimal。
- 独立系统盘保持 /dev/sda /dev/sg0，根文件系统仍 /dev/mapper/ctyunos-root。
- VD 和 JBOD 两个场景现均已验证 PASS。原目标盘 Media Error Count=4446 为既有基线，本轮前后值相同；本测试不构成介质健康验收。

## 证据

- 原始证据/precheck.txt：实机身份、阵列、挂载、任务和重建基线。
- 原始证据/prepare_jbod.txt：目标保护门禁、删除 VD11、设置 JBOD 及回读。
- 原始证据/set_bootdrive.txt：原物理盘命令 on/off/on 和三次查询。
- 原始证据/reboot_once.txt、boot_poll.txt：一次重启与连接恢复时间。
- 原始证据/postcheck.txt：重启后状态及自动判定。
- 原始证据/remote/mapping_after.json、kernel_mapping_after.txt：结构化 SG 映射和启动内核枚举证据。
- SHA256SUMS.txt：交付文件完整性清单。
'''
(case/'测试记录.md').write_text(report,encoding='utf-8')
manifest=[]
for p in sorted(case.rglob('*')):
    if p.is_file() and p.name!='SHA256SUMS.txt':manifest.append(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(case).as_posix())
(case/'SHA256SUMS.txt').write_text('\n'.join(manifest)+'\n',encoding='utf-8')
overview=Path.cwd()/'14、bootdrive硬盘定序'/'RESULT.md'
overview.write_text('''# bootdrive 硬盘定序测试汇总

2026-10-21，主机 10.8.149.176（SN QMR805KC0006A），众星微 10i 卡 /c1。

| 场景 | 设置、查询和重启定序 | 记录 |
| --- | --- | --- |
| VD | PASS，3/3 项满足，目标原 VD11 | [VD 测试记录](bootdrive硬盘定序/20261021_host176_VD11/测试记录.md) |
| JBOD | PASS，3/3 项满足，目标 65:15，SN 69HV1E3E | [JBOD 补测记录](bootdrive硬盘定序/20261021_host176_JBOD/测试记录.md) |

总体验收：PASS。物理盘接口适用于 JBOD，RAID 成员盘通过 VD 接口设置。

最终配置：原 VD11 已删除，65:15 为 JBOD BootDrive（PD:65_15），重启后 /dev/sdb /dev/sg1；其余 10 个 VD 全部 Optimal，11 块成员盘 Online，系统盘为独立 /dev/sda /dev/sg0。后续测试须重新核对盘符，不得沿用历史映射。
''',encoding='utf-8')
print('REPORT='+str(case/'测试记录.md'));print('VERIFIED_FILES='+str(len(manifest)))
