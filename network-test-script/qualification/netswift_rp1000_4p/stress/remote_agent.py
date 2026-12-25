#!/usr/bin/env python3
import pathlib,runpy,time,json
from lib import ipv6
# OS_ONLY_SCOPE: user excluded all BMC collection on 2026-12-02.
from lib import monitoring,inventory
from lib import affinity
# The source IRQ planner expects integer CPU IDs but validation stores a display string.
_original_irq_plan=affinity._prepare_irq_plan
def irq_plan(bindings,tune_irq):
    if not tune_irq:return _original_irq_plan(bindings,tune_irq)
    normalized={name:dict(binding,irq_cpus=sorted(binding['irq_set'])) for name,binding in bindings.items()}
    return _original_irq_plan(normalized,tune_irq)
affinity._prepare_irq_plan=irq_plan
_os_original_snapshot=monitoring.snapshot
def os_only_snapshot(req):
    return _os_original_snapshot(dict(req,include_bmc_sel=False))
monitoring.snapshot=os_only_snapshot
inventory._TOOL_SPECS.pop('ipmitool',None)
_original_precheck=ipv6.precheck
_original_restore=ipv6.restore
def precheck(req):
    deadline=time.monotonic()+30
    while True:
        try:return _original_precheck(req)
        except RuntimeError as exc:
            if 'Physical link is not UP:' not in str(exc) or time.monotonic()>=deadline:raise
            time.sleep(1)
def restore(req):
    result=_original_restore(req)
    if result.get('status')!='RESTORE_FAILED' or not result.get('errors') or not all('restoration mismatch:' in e for e in result['errors']):return result
    root=pathlib.Path(req['run_dir'])
    (root/('rp1000_restore_initial_'+str(time.time_ns())+'.json')).write_text(json.dumps(result,indent=2))
    state=json.loads((root/'ipv6_state.json').read_text());deadline=time.monotonic()+30;started=time.monotonic()
    while time.monotonic()<deadline:
        links=ipv6._links();matches=True
        for port in state['ports']:
            old=state['interfaces'][port['iface']];live=ipv6._snapshot(port,links[port['iface']])
            if any(live[k]!=old[k] for k in ['mtu','up','pause','disable_ipv6']) or live['ring']['current']!=old['ring']['current']:matches=False
        if matches:
            final=_original_restore(req);final['link_settle_waited_seconds']=round(time.monotonic()-started,3);return final
        time.sleep(1)
    return result
ipv6.precheck=precheck
ipv6.restore=restore
runpy.run_path(str(pathlib.Path(__file__).with_name('cx6_remote_agent_original.py')),run_name='__main__')
