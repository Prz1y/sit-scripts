from pathlib import Path
import json,shutil,time
import cases
root=Path(__file__).resolve().parent;folder=root/'final_checks';folder.mkdir(exist_ok=True)
assert json.loads((root/'R087_formal/result.json').read_text())['result']=='P'
cases.idle();mapping=cases.mapping()
for sn,(ctrl,node) in mapping.items():
    data=json.loads(cases.capture(folder/sn,'final_identity',['nvme','id-ctrl',ctrl,'-o','json'])[0].stdout)
    assert data['fr'].strip()=='U4A00004'
    smart=json.loads(cases.capture(folder/sn,'final_smart',['nvme','smart-log',ctrl,'-o','json'])[0].stdout)
    assert smart['critical_warning']==0 and smart['media_errors']==0
    slot={'0000:6d:00.0':'29','0000:6e:00.0':'30','0000:a9:00.0':'39','0000:aa:00.0':'40'}[cases.TARGETS[sn]]
    assert (Path('/sys/bus/pci/slots')/slot/'power').read_text().strip()=='1'
cases.capture(folder,'final_list',['nvme','list'])
cases.capture(folder,'module_path',['modinfo','-n','nvme'])
cases.capture(folder,'dmesg_before_cleanup',['dmesg'])
cases.capture(folder,'sel_before_cleanup',['ipmitool','sel','elist'])
sys_log = next((p for p in (Path('/var/log/messages'), Path('/var/log/syslog')) if p.exists()), None)
if sys_log is not None:
    shutil.copy2(sys_log, folder/'messages_before_cleanup.log')
    cases.capture(folder,'truncate_messages',['truncate','-s','0',str(sys_log)])
elif shutil.which('journalctl'):
    cases.capture(folder,'journal_before_cleanup',['journalctl','--no-pager'])
cases.capture(folder,'clear_dmesg',['dmesg','-C'])
for service in ['rsyslog','systemd-journald']:
    active,_=cases.capture(folder,'active_'+service,['systemctl','is-active',service],check=False)
    if active.returncode==0:cases.capture(folder,'restart_'+service,['systemctl','restart',service])
cases.capture(folder,'clear_sel',['ipmitool','sel','clear'])
time.sleep(3)
cases.capture(folder,'sel_after_cleanup',['ipmitool','sel','info'])
(folder/'result.json').write_text(json.dumps({'result':'P','finished':cases.now(),'all_four_online':True,'firmware':'U4A00004','slots_powered_on':True,'workloads_active':False,'preserved_logs_then_cleared':['dmesg','messages','SEL']},indent=2))
print('FINAL CHECK PASS: four expected drives online; firmware U4A00004; slots on; no workload; logs archived before cleanup.')
