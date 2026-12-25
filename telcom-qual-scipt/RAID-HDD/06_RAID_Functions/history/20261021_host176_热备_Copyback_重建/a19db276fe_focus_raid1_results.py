from pathlib import Path
import shutil,datetime,re,json
root=Path.cwd();work=root/'outputs/20261021_host176_热备_Copyback_重建'
case=root/'12、重建功能测试/系统下重建功能测试/20261021_host176_RAID1'
old=case/'阶段记录.md'
stamp=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d_%H%M%S')
backup=work/('结果整理前备份_'+stamp);backup.mkdir()
shutil.copy2(old,backup/'系统下重建_阶段记录.md')
report='''# RAID1 系统下重建测试记录

测试日期：2026-10-21。范围：本轮成功完成的 RAID1 拔盘、换盘及自动重建。

## 环境

- 主机：10.8.149.176；系统序列号：QMR805KC0006A。
- 控制器：/c1，3260-10i；卡序列号：P02010060AS14347；PCI：0000:41:00.1。
- 固件：2.7.0.22；CLI/驱动：2.9.0.13。
- 逻辑盘：VD0，RAID1，32.000 GB；NAA：22a5000155f71d1a。
- 拔出成员：65:13，SN 69HV9T8F。
- 保留成员：65:5，SN 66JP3XUL。
- 替换成员：插入同一槽位65:13，SN 66JP8LNL，WUH722424ALE604。
- 本轮无fio读写负载；EmergencyUG=Off，防止未配置盘在换盘前被征用为紧急热备。

## 本轮结果

**RAID1 自动重建功能 PASS。** 换盘后自动重建完成，VD0恢复Optimal，两块成员均Online。

| 检查项 | 实测证据 | 结果 |
| --- | --- | --- |
| 拔出识别 | SEL ae记录16:40:37 Drive Present Deasserted；CLI确认65:13不在位、VD0 Dgrd，65:5保持Online | PASS |
| 拔盘后故障灯 | 用户现场反馈“亮了” | 已确认 |
| 替换盘识别 | 65:13识别到SN 66JP8LNL；控制器记录插入及自动重建开始 | PASS |
| 重建中状态 | CLI显示Rebuild，采到11%；BMC Redfish显示Degraded、Rebuild in progress，采到36% | PASS |
| 重建完成 | SEL c0/c1记录16:46:35开始、16:48:37完成，约122秒；控制器记录Rebuild completed | PASS |
| 完成后成员 | VD0 Optimal，65:13/66JP8LNL和65:5/66JP3XUL均Online，NAA不变 | PASS |

未执行手动start rebuild。控制器原始记录包含：

```text
Rebuild automatically started on PD 21(e65/s13)
Rebuild completed on PD 21(e65/s13)
Rebuild completed on VD/DG 0/0
VD/DG 0/0 is now OPTIMAL
```

原始控制器事件时间与OS/SEL相差8小时，日志保留原文；表内重建起止使用SEL时间。

## 回插后复核

2026-10-21 16:53:41–16:53:45：VD0仍为Optimal，65:13/66JP8LNL和65:5/66JP3XUL均Online，NAA保持22a5000155f71d1a。

## 验收待补

本轮已确认拔盘后故障灯亮；重建过程中灯的颜色、闪烁状态未获得现场确认，BMC web页面显示尚未验证。已完成的功能结果与这些待补项分开记录。

## 原始证据

证据目录：outputs/20261021_host176_热备_Copyback_重建/。

- noio_retry_after_pull.txt、raw/os_noio_retry/after_pull/：拔出后缺盘及降级。
- raw/os_noio_retry/observe/：本轮连续状态采集。
- bmc_noio_retry_degraded/、bmc_noio_retry_rebuilding/：BMC降级及重建中的原始资源。
- noio_verify_final.txt、raw/os_noio_retry/final/：重建完成、成员状态、SEL与控制器事件。
- raid1_reinsert_check.txt：回插后RAID1复核。
'''
old.write_text(report,encoding='utf-8')
(case/'测试记录.md').write_text(report,encoding='utf-8')
# Keep the other RAID1 case records focused on their own successful runs.
paths=[root/'11、Global Hot Spare&Copyback功能测试/Global Hot Spare功能测试/20261021_host176_RAID1/测试记录.md',root/'11、Global Hot Spare&Copyback功能测试/Copyback功能测试/20261021_host176_RAID1/测试记录.md']
for i,p in enumerate(paths):
 shutil.copy2(p,backup/(str(i)+'_'+p.parent.parent.name+'.md'))
 s=p.read_text(encoding='utf-8')
 if i==0:
  s=s.replace('删除65:13（69HV9T8F）对应的单盘RAID0 VD9，执行','将65:13（69HV9T8F）准备为UGood，执行')
  s=s.split('\n## 下一阶段')[0].rstrip()+'\n'
 else:
  s=s.replace('从单盘RAID0 VD8释放65:12（66J94GML，WWN5000CCA2FAE05722）为UGood。','替换盘65:12（66J94GML，WWN5000CCA2FAE05722）已准备为UGood。')
  s=s.replace('；65:15仍JBOD BootDrive','')
  s=s.split('\n## 后续配置变更')[0].rstrip()+'\n'
 p.write_text(s,encoding='utf-8')
for p in [old,case/'测试记录.md']+paths:
 s=p.read_text(encoding='utf-8')
 for forbidden in ['误拔','UBad','VD2','VD10','RAID0','VD6','VD8','VD9']:
  assert forbidden not in s,(p,forbidden)
assert '16:46:35' in report and '16:48:37' in report
(work/'结果整理校验.json').write_text(json.dumps({'范围':'仅本轮成功的RAID1测试','无关内容检查':'PASS','本轮起止':'16:46:35–16:48:37','原始日志':'保持原样','备份':str(backup),'输出':str(case/'测试记录.md')},ensure_ascii=False,indent=2),encoding='utf-8')
with (work/'当前阶段.md').open('a',encoding='utf-8') as f:f.write('\n用户最新要求：测试结果仅保留成功的RAID1轮次，不包含重试准备和与RAID1无关事件。已重整系统下重建阶段记录.md及测试记录.md，功能PASS，重建灯态/BMC网页待补如实保留。两份GHS/Copyback记录亦清除无关VD与陈旧下一步描述。原始日志保持原样。16:53:45复核RAID1 Optimal，65:13/66JP8LNL+65:5/66JP3XUL Online。EmergencyUG仍Off，后续用例结束后需按原基线恢复On。\n')
print('RAID1_ONLY_REPORTS_VERIFIED=4')
print('REPORT='+str(case/'测试记录.md'))
