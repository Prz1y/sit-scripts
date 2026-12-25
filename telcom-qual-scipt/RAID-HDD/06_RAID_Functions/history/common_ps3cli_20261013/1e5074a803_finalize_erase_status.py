from pathlib import Path
import json,zipfile,hashlib,shutil
project=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
root=project/'7、存储控制器管理软件测试';case=root/'存储控制器管理工具常用命令测试';work=Path(__file__).parent
summary=root/'RESULT.md';s=summary.read_text(encoding='utf-8')
s=s.replace('Erase and patrol-read were not started, per the operator\'s instruction to handle long items on separate disks.','The later operator authorization enabled erase/patrol testing: temporary 1GB logical erase completed (PASS), patrol pause/resume succeeded (PASS), and the 24TB physical erase/full patrol iteration are RUNNING. Current state and completion gates are in 存储控制器管理工具常用命令测试/长项运行状态/STATUS.md.')
s=s.replace('Final restored state:', 'Short-run restored state before the later erase extension:')
s+='\nCurrent long-run fixture: original RAID0 restored to 44702GB; RAID5/RAID10 retained; RAID1 temporarily absent while slot6 erases and slot7 is JBOD. A verified server tmux monitor records progress every 10 minutes and recreates RAID1 only after a native physical-erase completion event. Full completion and final logs are pending.\n'
summary.write_text(s,encoding='utf-8')
p=case/'RESULTS.json';data=json.loads(p.read_text(encoding='utf-8'));data.pop('not_executed_long_items',None)
data['short_run_historical_restoration']={k:data.pop(k) for k in ['restoration','restored_vds','restored_pds']}
data['erase_and_patrol_extension']={'logical_erase':'PASS','logical_erase_event':'0x0006eef8','patrol_pause_resume':'PASS','physical_erase':'RUNNING','physical_erase_percent':1,'full_patrol_iteration':'RUNNING','baseline_patrol_iterations':2,'snapshot':'2026-10-13T17:46:53+08:00','jbod_erase_success_record':False,'current_vds':3,'raid1_restoration':'PENDING_CONFIRMED_PHYSICAL_ERASE_COMPLETION','monitor_tmux':'ps3cli_erase_patrol_20261013','full_case':'NOT_CLAIMED_PASS'}
p.write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n',encoding='utf-8')
shutil.copy2(work/'monitor_runtime_terminal.txt',case/'长项运行状态/monitor_runtime_terminal.txt')
shutil.copy2(work/'deploy_monitor_terminal.txt',case/'长项运行状态/deploy_monitor_terminal.txt')
zip_path=root/'存储控制器管理工具常用命令测试_成功记录及长项状态_20261013.zip'
with zipfile.ZipFile(zip_path,'w',zipfile.ZIP_DEFLATED) as z:
 for item in case.rglob('*'):
  if item.is_file():z.write(item,item.relative_to(case))
with zipfile.ZipFile(zip_path) as z:
 assert z.testzip() is None
 for item in case.rglob('*'):
  if item.is_file():assert hashlib.sha256(z.read(item.relative_to(case).as_posix())).digest()==hashlib.sha256(item.read_bytes()).digest()
note=work/'HANDOFF_ERASE_PATROL.md'
note.write_text('Active native physical erase and original patrol iteration, server serial QMR805KC0006A. Remote base /root/ps3cli_erase_patrol_20261013_1728; tmux ps3cli_erase_patrol_20261013. Logical erase completed event 0x0006eef8. Native physical erase slot6 DID25, SN66JP6XEL; no abort issued. Monitor captures every 600s, native completion event gates RAID1 restoration, PR iterations>2 gates full iteration completion. Monitor uses process-substitution tee, so the child bash shown in ps is the output handler, not a second monitor. Need collect completed/ and monitor/end.txt after completion, review errors in the test window, update results/ZIP. Do not claim RAID1 restored or long items PASS before that evidence. JBOD erase failed, excluded from delivery; exact attempts in working archive. BMC Web check delegated to operator.\n',encoding='utf-8')
print('RESULTS_UPDATED; ZIP_CRC_AND_PER_FILE_SHA256=PASS')