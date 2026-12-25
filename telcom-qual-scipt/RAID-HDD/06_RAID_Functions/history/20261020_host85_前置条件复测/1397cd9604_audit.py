from pathlib import Path
import json
import re
import shutil

stage = Path(__file__).resolve().parent
project = stage.parent.parent
raw = stage / 'raw'
read = lambda p: p.read_text(encoding='utf-8')
checks = {}
erase = raw / 'erase_prerequisites'
checks['擦除原盘身份与JBOD起点'] = 'PPHA391P' in read(erase / 'eligible_jbod.txt') and bool(re.search(r'\|0:2\s*\|22\s*\|JBOD', read(erase / 'eligible_jbod.txt')))
checks['UGood擦除前置状态'] = bool(re.search(r'\|0:2\s*\|22\s*\|UGood', read(erase / 'ready_for_erase.txt')))
checks['擦除启动成功'] = 'Status      = Success' in read(erase / 'prepared_erase_start.txt')
checks['擦除实际运行'] = bool(re.search(r'\|/c1/e0/s2\s*\|0\s*\|In Progress', read(erase / 'running_erase.txt')))
checks['擦除停止并恢复JBOD'] = 'Not in Progress' in read(erase / 'stopped_erase.txt') and bool(re.search(r'\|0:2\s*\|22\s*\|JBOD', read(erase / 'jbod_restored.txt')))
patrol = raw / 'prepared_patrol'
checks['巡读前置临时GHS'] = bool(re.search(r'\|0:2\s*\|22\s*\|GHS', read(patrol / 'eligible_target.txt')))
checks['原目标实际巡读'] = bool(re.search(r'\|/c1/e0/s2\s*\|0\s*\|In Progress', read(patrol / 'target_progress_1.txt')))
checks['8盘同次并发运行'] = len(re.findall(r'^\s*\|/c1/e0/s[0-7]\s*\|[^\n]*\|In Progress', read(patrol / 'all_progress_1.txt'), re.M)) == 8
checks['巡读停止并恢复JBOD'] = 'Not in Progress' in read(patrol / 'stopped_target.txt') and bool(re.search(r'\|0:2\s*\|22\s*\|JBOD', read(patrol / 'restored_jbod.txt')))
final = raw / 'final_restore'
sel = read(final / 'final_sel.txt')
checks['真实SEL故障与恢复'] = all(re.search(r'^\s*' + x + r'\s*\|\s*10/20/2026[^\n]*Drive Fault[^\n]*' + y, sel, re.M) for x, y in [('93', 'Asserted'), ('94', 'Deasserted')])
bmc = stage / 'BMC'
checks['BMC物理盘实际变化'] = 'HDD Offline' in read(bmc / '02_Offline物理盘页面.txt') and 'HDD Online' in read(bmc / '04_Online恢复物理盘页面.txt')
checks['BMC逻辑盘实际变化'] = 'RAID1 降级' in read(bmc / '03_RAID1降级页面.txt') and 'RAID1 最佳化' in read(bmc / '06_RAID1恢复最佳化页面.txt')
web_sel = read(bmc / '07_SEL系统日志页面.txt')
checks['BMC实际系统SEL'] = all(x in web_sel for x in ['147 BPDISK9_Status 2026/10/20 02:05:55 Asserted', '148 BPDISK9_Status 2026/10/20 02:12:43 Deasserted'])
checks['最终GHS及配置恢复'] = bool(re.search(r'\|0:2\s*\|22\s*\|GHS', read(final / 'final_pds.txt'))) and read(final / 'terminal.txt').rstrip().endswith('FINAL_RESTORATION_VERIFIED')
for name in ['final_init.txt', 'final_bgi.txt', 'final_cc.txt', 'final_erase.txt', 'final_rebuild.txt']:
    checks[name + '无后台运行'] = not bool(re.search(r'\|In Progress\s*\|', read(final / name)))
checks['巡读Auto并发4已停止'] = all(re.search(pat, read(final / 'final_pr.txt')) for pat in [r'PR Mode\s*\|Auto', r'PR MaxConcurrentPd\s*\|4', r'PR Current State\s*\|Stopped'])
previous = project / 'outputs/20261015_host85_第9项补测/raw/parallel_locate/terminal.txt'
old_text = read(previous)
checks['三类定位原命令均成功'] = all(command in old_text for command in ['ps3cli /c1 /e0 /s3 start locate', 'ps3cli /c1 /v0 start locate', 'ps3cli /c1 /e0 /s2 start locate', 'ps3cli /c1 /e0 /s3 abort locate', 'ps3cli /c1 /v0 abort locate', 'ps3cli /c1 /e0 /s2 abort locate']) and 'EXIT_CODE=1' not in old_text
logical = project / '9、存储控制器功能测试/硬盘定位功能、状态设置功能测试/20261014_host85_OS/erase_logical/completion_event.txt'
checks['既有逻辑擦除完成事件'] = 'Erase completed on VD/DG 0/0' in read(logical)
assert all(checks.values()), checks
(stage / '逐项验收审计.json').write_text(json.dumps(checks, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps(checks, ensure_ascii=False, indent=2))

case = project / '9、存储控制器功能测试/硬盘定位功能、状态设置功能测试'
summary = '''# 硬盘定位、状态设置、擦除及巡检结果

判定：PASS。按已确认的命令功能及物理操作启动、运行、停止口径验收，2026-10-20。

原直通盘槽位 2、序列号 PPHA391P 经前置准备流程完成操作：擦除时为 UGood，巡读时为临时 GHS；分别取得原生 In Progress 与停止回读，随后恢复 JBOD。原用例未要求操作全程保持 JBOD；本记录不声称 JBOD 状态原生直接执行成功，也不声称全介质操作自然完成。

本轮实测 Offline/Online 在 CLI 与 BMC Web 一致更新，RAID1 降级后恢复最佳化；系统 SEL 新增 0x93/0x94 两条真实故障及恢复事件，BMC 页面为十进制 ID 147/148。三类定位命令及既有逻辑擦除证据继续有效。

最终槽位 2 恢复原 GHS，原 VD 几何及标识、独立 18i 配置均与基线一致；巡读为 Auto、并发 4 且已停止，无初始化、擦除、重建或 CC 任务运行。

最新证据：`20261020_host85_前置条件复测/日志/验收结果.txt`，以及同目录截图、完整成功回显和实际执行脚本。
既有成功记录：`20261014_host85_OS`、`20261015_host85_补测`。
'''
case_summary = case / 'RESULT.md'
backup_dir = stage / '历史说明修改前备份'
backup_dir.mkdir(exist_ok=True)
if case_summary.exists() and read(case_summary) != summary:
    backup = backup_dir / 'RESULT_修改前.md'
    if not backup.exists():
        shutil.copy2(case_summary, backup)
case_summary.write_text(summary, encoding='utf-8')
old_report = project / 'outputs/20261015_host85_第9项补测/补测结论.md'
old = read(old_report)
header = '> 历史记录说明：2026-10-20 已按实际前置流程复测通过。本文件保留旧轮次记录；当前结论以第 9 项对应子目录的 RESULT.md 和 20261020_host85_前置条件复测/日志/验收结果.txt 为准。\n\n'
if not old.startswith(header):
    prior_backup = backup_dir / '补测结论_20261016_原文.md'
    if not prior_backup.exists():
        shutil.copy2(old_report, prior_backup)
    old_report.write_text(header + old, encoding='utf-8')
