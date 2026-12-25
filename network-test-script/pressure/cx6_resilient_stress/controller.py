#!/usr/bin/env python3
"""Foreground two-host NIC stress controller. Never changes storage workloads."""
import argparse,concurrent.futures,csv,datetime,hashlib,json,os,pathlib,signal,sys,time,traceback,fcntl,base64
from lib.common import now,write_json
from lib.transport import Endpoint,parallel
from lib.resilience import independent_requests,poll_observations,monitoring_failed

CASE_ROWS={'bond_mode1':(171,176),'bond_mode2':(177,182),'bond_mode4':(183,188),'bond_mode6':(189,194),'ib':(195,195),'physical':(170,170)}
TERMINAL={'COMPLETED','FAILED','INTERRUPTED','LEASE_EXPIRED','ERROR','STOPPED'}
class Blocked(RuntimeError):pass

def plan(cfg,mode):
    durations={'physical':172800,'ib':cfg['durations'].get('ib_seconds')}
    durations.update({'bond_mode'+str(m):21600 for m in (1,2,4,6)})
    return [{'case':k,'rows':CASE_ROWS[k],'formal_seconds':v,'duration_seconds':cfg.get('smoke_seconds',30) if mode=='smoke' else v} for k,v in sorted(durations.items(),key=lambda x:(x[1] if x[1] is not None else float('inf'),list(CASE_ROWS).index(x[0])))]

def endpoint_requests(cfg,token,case,root):
    return {role:{'token':token,'run_dir':str(pathlib.PurePosixPath(root)/token/case/role),'interfaces':[p[role]['iface'] for p in cfg['ports']],'management_interfaces':host.get('management_interfaces',[])} for role,host in cfg['hosts'].items()}

def checks(cfg,eps,output,resume=False):
    req={role:{'interfaces':[p[role]['iface'] for p in cfg['ports']]} for role in eps}
    inv=parallel(eps,'inventory.collect',req)
    for role,data in inv.items():
        write_json(output/(role+'_inventory.json'),data)
        serial=data.get('chassis_serial',data.get('serial'))
        if serial!=cfg['hosts'][role]['expected_serial']:raise Blocked('Chassis identity mismatch '+role+': '+str(serial))
        for port in cfg['ports']:
            actual=data['interfaces'][port[role]['iface']]
            if not resume and actual.get('mac','').lower()!=port[role]['mac'].lower():raise Blocked('Port MAC changed '+role+'/'+port['id'])
            if actual.get('bdf')!=port[role]['expected_bdf']:raise Blocked('Port BDF mismatch '+role+'/'+port['id'])
            if resume and port[role]['mac'].lower() not in (str(actual.get('mac','')).lower(),str(actual.get('permanent_mac','')).lower()):raise Blocked('Resume port MAC identity mismatch '+role+'/'+port['id'])
        print(now(),role,'identity',serial,'storage processes',len(data.get('storage_processes',[])),flush=True)
    return inv

def bound_argv(cfg,role,port,tool,args):
    b=port[role]['binding'];return ['numactl','--physcpubind='+b['app_cpus'],'--membind='+str(b['mem_node']),tool]+args

def targets(cfg,case):
    if not case.startswith('bond_'):return cfg['ports']
    out=[]
    for i,members in enumerate(cfg['bond_members']):
        p=cfg['ports'][members[0]];secondary=cfg['ports'][members[1]]
        backup_positions=cfg.get('backup_positions_by_mode',{}).get(case,[[1],[0]] if case=='bond_mode1' else [[],[]])[i]
        if any(x<0 or x>=len(members) for x in backup_positions):raise Blocked('Invalid backup member position')
        rates=[cfg['ports'][n].get('nominal_gbps',cfg['nominal_gbps']) for n in members]
        reference=sum(rate for pos,rate in enumerate(rates) if pos not in backup_positions)
        configured=cfg.get('bond_reference_gbps',{}).get(case)
        if configured is not None and configured!=reference:raise Blocked('Bond reference must equal aggregate minus backup member rates')
        t={'id':'bond'+str(i),'members':members,'backup_positions':backup_positions,'reference_gbps':reference}
        for role in cfg['hosts']:
            t[role]={'iface':'nst_bond'+str(i),'address':cfg['bond_addresses'][role][i],'binding':p[role]['binding'],'slaves':[p[role]['iface'],secondary[role]['iface']]}
            t[role]['primary']=t[role]['slaves'][i%2]
            if case=='bond_mode1':t[role]['binding']=cfg['ports'][members[i%2]][role]['binding']
            override=cfg.get('bond_binding_overrides',{}).get(case,{}).get(role,{}).get(t['id'])
            if override:t[role]['binding']=override
        out.append(t)
    return out

def _mean(samples):
    valid=[x for x in samples if x.get('gbps') is not None and x.get('end_seconds',0)>x.get('start_seconds',0)]
    secs=sum(x['end_seconds']-x['start_seconds'] for x in valid)
    return sum(x['gbps']*(x['end_seconds']-x['start_seconds']) for x in valid)/secs if secs else None


def driver_error_deltas(before,after):
    import re
    parse=lambda text:{m.group(1):int(m.group(2)) for m in re.finditer(r'^\s*([A-Za-z][\w]*):\s*(\d+)\s*$',text,re.M)}
    a=parse(before);b=parse(after)
    return {key:b[key]-value for key,value in a.items() if key in b and b[key]!=value and re.search(r'error|drop|discard|crc|out_of_buffer',key,re.I)}

def evaluate(case,mode,cfg,items,traffic_state):
    rows=[];states=[]
    jobs={j['id']:j for j in traffic_state.get('jobs',[])}
    for target in items:
        job=jobs.get(target['id'],{});samples=job.get('samples',[]);stats=job.get('stats',job.get('statistics',{}))
        avg=(stats.get('weighted_sum_gbps_seconds',0)/stats['total_sample_seconds']) if stats.get('total_sample_seconds') else _mean(samples)
        threshold=target.get('reference_gbps',cfg['nominal_gbps'])*cfg['minimum_ratio']
        low=[s for s in samples if s.get('gbps') is not None and s['gbps']<threshold]
        low_count=stats.get('low_interval_count',len(low))
        status='PASS' if job.get('phase')=='COMPLETED' and avg is not None and avg>=threshold else 'FAIL'
        if status=='FAIL' and any(x in str(job.get('reason','')) for x in ('RDMA report','RDMA sample','log size limit','valid samples')):status='BLOCKED'
        if job.get('phase')=='INTERRUPTED':status='INTERRUPTED'
        if status=='PASS' and mode=='formal' and low_count:status='REVIEW_REQUIRED'
        if status=='PASS' and mode=='smoke':status='SMOKE_PASS'
        rows.append({'case':case,'target':target['id'],'status':status,'average_gbps':avg,'minimum_gbps':stats.get('minimum_gbps',min((x['gbps'] for x in samples),default=None)),'threshold_gbps':threshold,'low_intervals':low_count,'measured_seconds':job.get('measured_seconds'),'exit_code':job.get('exit_code'),'reason':job.get('reason'),'sheet':'内核态功能测试','first_row':CASE_ROWS[case][0],'last_row':CASE_ROWS[case][1]});states.append(status)
    return rows

def review_evidence(mode,started,cleanup):
    findings=[]
    for role in ('dut','peer'):
        before=started.get(role,{}).get('snapshot',{})
        stops=[c.get('result',{}) for c in cleanup if c.get('role')==role and c.get('action')=='monitoring.stop']
        after=stops[-1].get('snapshot',{}) if stops else {}
        if not before or not after:findings.append({'role':role,'severity':'BLOCKED','reason':'Missing two-end monitoring snapshots'});continue
        for label,snap in [('before',before),('after',after)]:
            data=snap.get('interfaces',{})
            expected=set(snap.get('requested_interfaces',[]))
            observed={x.get('ifname') for x in data.get('links',[])}
            if data.get('command',{}).get('exit_code')!=0 or not observed or not expected.issubset(observed):
                findings.append({'role':role,'severity':'BLOCKED','reason':label+' required interface counter collection incomplete'})
        for label,snap in [('before',before),('after',after)]:
            sel=snap.get('bmc_sel',{})
            if sel.get('exit_code')!=0:findings.append({'role':role,'severity':'BLOCKED','reason':label+' BMC SEL unavailable'})
        journal=after.get('kernel_journal',{})
        if journal.get('exit_code')!=0:findings.append({'role':role,'severity':'BLOCKED','reason':'Test-window kernel journal unavailable'})
        import re
        related=[line for line in journal.get('stdout','').splitlines() if re.search(r'mlx5|NETDEV WATCHDOG|nst_bond|ens[25]f',line,re.I) and re.search(r'error|fail|timeout|reset|watchdog|fault',line,re.I)]
        if related:findings.append({'role':role,'severity':'REVIEW_REQUIRED','reason':'Related kernel events require review','lines':related})
        for name in before.get('physical_interfaces',[]):
            first=before.get('ethtool_stats',{}).get(name,{})
            last=after.get('ethtool_stats',{}).get(name,{})
            if first.get('exit_code')!=0 or last.get('exit_code')!=0:
                findings.append({'role':role,'severity':'BLOCKED','reason':name+' driver statistics collection unavailable'});continue
            deltas=driver_error_deltas(first.get('stdout',''),last.get('stdout',''))
            if deltas:findings.append({'role':role,'severity':'REVIEW_REQUIRED','reason':name+' driver error/drop counters changed','deltas':deltas})
        oldsel=set(before.get('bmc_sel',{}).get('stdout','').splitlines())
        newsel=[line for line in after.get('bmc_sel',{}).get('stdout','').splitlines() if line not in oldsel]
        if newsel:
            related_sel=[line for line in newsel if re.search(r'network|ethernet|\bNIC\b|PCI|link',line,re.I)]
            findings.append({'role':role,'severity':'REVIEW_REQUIRED' if related_sel else 'INFO','reason':'New BMC events retained for attribution','lines':newsel})
        oldlinks={x['ifname']:x for x in before.get('interfaces',{}).get('links',[])}
        for link in after.get('interfaces',{}).get('links',[]):
            prev=oldlinks.get(link['ifname'])
            if not prev:continue
            a=link.get('stats64',link.get('stats',{}));b=prev.get('stats64',prev.get('stats',{}))
            for direction in ('rx','tx'):
                for counter in ('errors','dropped'):
                    if counter not in a.get(direction,{}) or counter not in b.get(direction,{}):
                        findings.append({'role':role,'severity':'BLOCKED','reason':link['ifname']+' missing '+direction+' '+counter+' counter'});continue
                    delta=a.get(direction,{}).get(counter,0)-b.get(direction,{}).get(counter,0)
                    if delta:findings.append({'role':role,'severity':'REVIEW_REQUIRED','reason':link['ifname']+' '+direction+' '+counter+' delta='+str(delta)})
        monitor=stops[-1].get('state',{})
        if not stops[-1].get('ok') or not monitor.get('jobs') or monitor.get('phase') in ('STARTING','RUNNING','FAILED'):
            findings.append({'role':role,'severity':'BLOCKED','reason':'sar final state is missing, failed or not stopped'})
        if not any(j.get('id')=='sar_dev2' and j.get('log_tail') for j in monitor.get('jobs',[])):
            findings.append({'role':role,'severity':'BLOCKED','reason':'sar output evidence is missing'})
        if any(j.get('exit_code') not in (None,0,-2,130) for j in monitor.get('jobs',[])):
            findings.append({'role':role,'severity':'BLOCKED','reason':'sar monitoring exited abnormally'})
    return findings

class Runner:
    def __init__(self,cfg,args):
        self.cfg=cfg;self.args=args;self.package=str(pathlib.Path(__file__).resolve().parent)
        self.eps={r:Endpoint(h,h.get('package',self.package)) for r,h in cfg['hosts'].items()}
        self.token=args.resume_token or (args.mode.upper()+'_'+datetime.datetime.now().strftime('%Y%m%d_%H%M%S'))
        self.output=pathlib.Path(args.output)/self.token;self.output.mkdir(parents=True,exist_ok=True)
        self.root=cfg.get('remote_results_root','/dev/shm/nic_stress_suite/runs');self.summary=[]
        codehash=hashlib.sha256()
        for source in sorted(pathlib.Path(self.package).glob('*.py'))+sorted((pathlib.Path(self.package)/'lib').glob('*.py')):
            codehash.update(source.name.encode());codehash.update(source.read_bytes())
        self.manifest={'token':self.token,'mode':args.mode,'started':now(),'profile':cfg,'profile_sha256':hashlib.sha256(json.dumps(cfg,sort_keys=True).encode()).hexdigest(),'package_sha256':codehash.hexdigest(),'version':'0.1.0'}
        path=self.output/'manifest.json'
        if path.exists():
            old=json.loads(path.read_text())
            if old['profile_sha256']!=self.manifest['profile_sha256']:raise Blocked('Resume profile mismatch')
            if old.get('package_sha256') and old['package_sha256']!=self.manifest['package_sha256']:raise Blocked('Resume package hash mismatch')
            self.manifest=old
        else:write_json(path,self.manifest)

    def both(self,action,req,filename=None,timeout=90):
        value=parallel(self.eps,action,req,timeout)
        if filename:write_json(self.output/filename,value)
        return value



    def run_case(self,item):
        case=item['case'];duration=item['duration_seconds'];base=self.output/case
        blocked_reason=self.cfg.get('formal_blocked_cases',{}).get(case) if self.args.mode=='formal' else None
        if blocked_reason:
            base.mkdir(parents=True,exist_ok=True)
            rows=[{'case':case,'target':'all','status':'BLOCKED','reason':blocked_reason,'sheet':'内核态功能测试','first_row':CASE_ROWS[case][0],'last_row':CASE_ROWS[case][1]}]
            write_json(base/'result.json',{'case':case,'mode':self.args.mode,'rows':rows,'load_started':False,'finished':now()});self.summary.extend(rows);self.save_summary()
            print(now(),'FORMAL_BLOCKED',case,blocked_reason,flush=True);return
        if (base/'result.json').exists():
            old=json.loads((base/'result.json').read_text())
            if all(x['status'] in ('PASS','SMOKE_PASS') for x in old.get('rows',[])) and old.get('rows'):
                self.summary.extend(old['rows']);print('REUSE_COMPLETED',case,flush=True);return
            raise Blocked('Interrupted/failed case requires new attempt token: '+case)
        base.mkdir(parents=True,exist_ok=True)
        if not duration:
            rows=[{'case':case,'target':'all','status':'BLOCKED','reason':'Formal duration missing','first_row':CASE_ROWS[case][0],'last_row':CASE_ROWS[case][1]}]
            write_json(base/'result.json',{'status':'BLOCKED','rows':rows});self.summary.extend(rows);self.save_summary();return
        req=independent_requests(endpoint_requests(self.cfg,self.token,case,self.root),duration);items=targets(self.cfg,case)
        bondreq={r:dict(q,mode=int(case[-1]),allowed_interfaces=q['interfaces'],bonds=[{'name':t[r]['iface'],'slaves':t[r]['slaves'],'address':t[r]['address'],'primary':t[r]['primary'],'reference_gbps':t['reference_gbps']} for t in items]) for r,q in req.items()} if case.startswith('bond_') else None
        if bondreq:
            for q in bondreq.values():q['convergence_timeout']=self.cfg.get('lacp_convergence_seconds',45)
        if bondreq and case!='bond_mode1':
            for q in bondreq.values():
                for bond in q['bonds']:bond.pop('primary',None)
        clients={};servers={};states={};cleanup=[];error=None;rows=[];start=time.monotonic();monitor_started={};interrupted=False
        print('\n'+now(),'START',case,'duration',duration,'seconds',flush=True)
        reattach=False
        if self.args.resume_token:
            previous=self.both('traffic.status',{r:dict(q,refresh_lease=True) for r,q in req.items()})
            peer_previous=previous['peer']
            if peer_previous.get('ok') and (peer_previous.get('phase')=='COMPLETED' or (peer_previous.get('worker_alive') and previous['dut'].get('worker_alive'))):
                reattach=True
                for r in req:
                    req[r]['interfaces']=list(dict.fromkeys(req[r]['interfaces']+[t[r]['iface'] for t in items]));req[r]['journal_begin']=self.manifest['started']
                saved=base/'monitor_started.json'
                if saved.exists():monitor_started=json.loads(saved.read_text())
                print(now(),'REATTACH',case,'without setup or duplicate workers',flush=True)
            elif any(x.get('ok') for x in previous.values()):
                raise Blocked('Existing interrupted worker evidence retained; restore saved state and use a new attempt token')
        try:
            if not reattach:
                snapshots=self.both('monitoring.snapshot',req,case+'/before.json')
                if self.cfg.get('tune',{}).get('combined_channels') is not None:
                    tr={r:dict(q,tune=self.cfg['tune'],expected_macs={p[r]['iface']:p[r]['mac'] for p in self.cfg['ports']}) for r,q in req.items()}
                    tuned=self.both('tuning.apply',tr,case+'/channel_tuning.json')
                    if any(x.get('status')!='READY' for x in tuned.values()):raise Blocked(tuned)
                affinity_req={r:dict(q,bindings={p[r]['iface']:p[r]['binding'] for p in self.cfg['ports']},tune=self.cfg.get('tune',{})) for r,q in req.items()}
                af=self.both('affinity.apply',affinity_req,case+'/affinity.json')
                if any(x.get('status')=='BLOCKED' for x in af.values()):raise Blocked(af)
                if case.startswith('bond_'):
                    nr=bondreq
                    if int(case[-1])==2:
                        for r in nr:nr[r]['xmit_hash_policy']=self.cfg.get('mode2_xmit_hash_policy','layer3+4')
                    br=self.both('bonding.prepare',nr,case+'/bond_setup.json',120)
                    if any(x.get('status')!='READY' for x in br.values()):raise Blocked(br)
                    verified=self.both('bonding.verify',nr,case+'/bond_verified.json',120)
                    if any(x.get('status')!='READY' for x in verified.values()):raise Blocked(verified)
                else:
                    nr={r:dict(q,ports=[{'iface':t[r]['iface'],'address':t[r]['address'],'expected_mac':t[r]['mac']} for t in items]) for r,q in req.items()}
                    self.both('common.network_prepare',nr,case+'/network_setup.json')
                con={r:dict(q,pairs=[{'iface':t[r]['iface'],'peer_ip':t['peer' if r=='dut' else 'dut']['address'].split('/')[0],**({'peer_mac':t['peer' if r=='dut' else 'dut']['mac']} if not case.startswith('bond_') else {})} for t in items]) for r,q in req.items()}
                self.both('common.connectivity',con,case+'/connectivity.json')
                fw={r:dict(q,duration_seconds=duration,pairs=[{'iface':t[r]['iface'],'peer_ip':t['peer' if r=='dut' else 'dut']['address'].split('/')[0],'port':self.cfg['base_port']+idx} for idx,t in enumerate(items)]) for r,q in req.items()}
                self.both('common.firewall_prepare',fw,case+'/firewall.json')
                for r in req:
                    req[r]['interfaces']=list(dict.fromkeys(req[r]['interfaces']+[t[r]['iface'] for t in items]))
                for r in req:
                    req[r]['journal_begin']=now();req[r]['monitor_duration_seconds']=duration+900;req[r]['monitor_cpus']='2' if r=='dut' else '3'
                monitor_started=self.both('monitoring.start',req,case+'/monitor_started.json')
                if any(not x.get('ok') for x in monitor_started.values()):raise Blocked('Required sar monitor could not start')
                synchronized_start=time.time()+self.cfg.get('synchronized_start_seconds',8)
                for idx,t in enumerate(items):
                    port=self.cfg['base_port']+idx;server_ip=t['dut']['address'].split('/')[0];client_ip=t['peer']['address'].split('/')[0]
                    streams=self.args.streams or self.cfg.get('case_parallel_streams',{}).get(case,self.cfg['parallel_streams'])
                    if case=='ib':
                        av={}
                        for r in ('dut','peer'):
                            rd=t[r]['rdma'];av[r]=['ib_write_bw','-d',rd['device'],'-i',str(rd.get('port',1)),'-x',str(rd['gid']),'-p',str(port),'-F','--report_gbits','--run_infinitely']+([] if r=='dut' else [server_ip])
                            av[r]=bound_argv(self.cfg,r,t,av[r][0],av[r][1:])
                        kind='rdma'
                    else:
                        tool=self.cfg['iperf_binary'];av={
                            'dut':bound_argv(self.cfg,'dut',t,tool,['-s','-B',server_ip,'-p',str(port),'-w',self.cfg['socket_window'],'-i','2','-f','g']),
                            'peer':bound_argv(self.cfg,'peer',t,tool,['-c',server_ip,'-B',client_ip,'-p',str(port),'-w',self.cfg['socket_window'],'-i','2','-t',str(duration),'-P',str(streams),'-f','g'])}
                        if streams>1:av['peer'].append('--sum-only')
                        av['peer']+=['--txstart-time',str(round(synchronized_start,3))]
                        kind='iperf'
                    servers[t['id']]={'id':t['id'],'argv':['stdbuf','-oL','-eL']+av['dut'],'duration_seconds':duration+600,'kind':'listener','iface':t['dut']['iface']}
                    clients[t['id']]={'id':t['id'],'argv':['stdbuf','-oL','-eL']+av['peer'],'duration_seconds':duration,'kind':kind,'iface':t['peer']['iface'],'threshold_gbps':t.get('reference_gbps',self.cfg['nominal_gbps'])*self.cfg['minimum_ratio']}
                sr=dict(req['dut'],jobs=list(servers.values()))
                cr=dict(req['peer'],jobs=list(clients.values()))
                if not self.eps['dut'].call('traffic.start',sr).get('ok'):raise Blocked('Server worker failed to start')
                time.sleep(2)
                if not self.eps['peer'].call('traffic.start',cr).get('ok'):raise Blocked('Client worker failed to start')
            while True:
                statuses,mon=poll_observations(self,req,base)
                if monitoring_failed(mon,statuses):raise Blocked('Required monitoring stopped before traffic completed')
                write_json(base/'progress.json',statuses);states=statuses
                peer=statuses['peer'];parts=[]
                for job in peer.get('jobs',[]):parts.append(job['id']+' '+str(job.get('current_gbps'))+'Gb/s '+str(round(job.get('measured_seconds',0) or 0,1))+'/'+str(duration)+'s '+job.get('phase','?'))
                print(now(),case,' | '.join(parts),flush=True)
                if peer.get('phase') in TERMINAL:break
                if statuses['dut'].get('phase') in ('FAILED','INTERRUPTED','LEASE_EXPIRED','ERROR','STOPPED'):raise Blocked('Server stopped before workload completed')
                if time.monotonic()-start>duration+180:raise Blocked('Workload exceeded completion deadline')
                time.sleep(float(self.cfg.get('control_poll_seconds',10)))
            rows=evaluate(case,self.args.mode,self.cfg,items,states['peer'])
        except Exception as exc:
            error=str(exc);print(now(),'CASE_BLOCKED',case,error[:700],flush=True)
        except KeyboardInterrupt:
            interrupted=True;error='User interrupted this attempt; continuous duration is incomplete'
            raise
        finally:
            for role in ('peer','dut'):
                for action in ('traffic.stop','monitoring.stop'):
                    try:cleanup.append({'role':role,'action':action,'result':self.eps[role].call(action,bondreq[role] if action=='bonding.restore' else req[role])})
                    except Exception as exc:cleanup.append({'role':role,'action':action,'error':str(exc)})
            try:self.both('monitoring.snapshot',req,case+'/after.json')
            except Exception as exc:cleanup.append({'action':'snapshot','error':str(exc)})
            restore_actions=['common.firewall_restore','bonding.restore' if case.startswith('bond_') else 'common.network_restore','affinity.restore']
            if self.cfg.get('tune',{}).get('combined_channels') is not None:restore_actions.append('tuning.restore')
            for action in restore_actions:
                for role in ('peer','dut'):
                    try:cleanup.append({'role':role,'action':action,'result':self.eps[role].call(action,bondreq[role] if action=='bonding.restore' else req[role])})
                    except Exception as exc:cleanup.append({'role':role,'action':action,'error':str(exc)})
            write_json(base/'cleanup.json',cleanup)
            restore_bad=any('error' in c or c.get('result',{}).get('status') in ('RESTORE_FAILED','BLOCKED','ERROR','PARTIAL','RESTORE_PARTIAL') for c in cleanup)
            if restore_bad:error=(error or '')+'; restoration needs review'
            if not rows:rows=[{'case':case,'target':'all','status':'BLOCKED','reason':error,'sheet':'内核态功能测试','first_row':CASE_ROWS[case][0],'last_row':CASE_ROWS[case][1]}]
            if error:
                for row in rows:row['status']='INTERRUPTED' if interrupted else 'BLOCKED';row['reason']=error
            findings=review_evidence(self.args.mode,monitor_started,cleanup)
            acceptance_findings=[x for x in findings if x['severity'] in ('BLOCKED','REVIEW_REQUIRED')]
            if self.args.mode=='formal' and acceptance_findings:
                severity='BLOCKED' if any(x['severity']=='BLOCKED' for x in acceptance_findings) else 'REVIEW_REQUIRED'
                for row in rows:
                    if row['status']=='PASS':row['status']=severity
            result={'case':case,'mode':self.args.mode,'finished':now(),'rows':rows,'error':error,'restoration_verified':not restore_bad,'evidence_findings':findings}
            for role in self.eps:
                try:
                    archive=self.eps[role].call('common.archive',req[role],timeout=90)
                    data=base64.b64decode(archive.pop('zip_base64'));assert hashlib.sha256(data).hexdigest()==archive['sha256']
                    (base/(role+'_raw.zip')).write_bytes(data);write_json(base/(role+'_transfer_manifest.json'),archive)
                except Exception as exc:
                    result.setdefault('collection_errors',[]).append({'role':role,'error':str(exc)})
                    for row in rows:row['status']='BLOCKED';row['reason']='Required two-end evidence collection failed'
            write_json(base/'result.json',result);self.summary.extend(rows);self.save_summary()
            if restore_bad:raise Blocked('Stop further cases until failed restoration is resolved')

    def save_summary(self):
        write_json(self.output/'summary.json',self.summary)
        fields=list(dict.fromkeys(k for row in self.summary for k in row))
        with (self.output/'summary.csv').open('w',encoding='utf-8-sig',newline='') as f:
            w=csv.DictWriter(f,fieldnames=fields);w.writeheader();w.writerows(self.summary)

    def run(self):
        checks(self.cfg,self.eps,self.output,resume=bool(self.args.resume_token))
        for item in plan(self.cfg,self.args.mode):
            if self.args.case and item['case'] not in self.args.case:continue
            self.run_case(item)
        expected={x['case'] for x in plan(self.cfg,self.args.mode) if not self.args.case or x['case'] in self.args.case}
        for missing in sorted(expected-{x['case'] for x in self.summary}):
            self.summary.append({'case':missing,'target':'all','status':'BLOCKED','reason':'Expected case has no result rows'})
        self.save_summary()
        status='COMPLETED' if self.summary and all(x['status'] in ('PASS','SMOKE_PASS') for x in self.summary) else 'COMPLETED_WITH_GAPS'
        write_json(self.output/'completion.json',{'status':status,'mode':self.args.mode,'finished':now(),'rows':len(self.summary),'selected_cases':self.args.case or list(CASE_ROWS),'suite_complete':not bool(self.args.case) and status=='COMPLETED'})
        print(now(),'RESULT',status,str(self.output),flush=True)
        return 0 if status=='COMPLETED' else 2

def main():
    ap=argparse.ArgumentParser();ap.add_argument('action',choices=['plan','precheck','run','status','resume','tune'])
    ap.add_argument('--profile',default=str(pathlib.Path(__file__).parent/'profiles/cx6_25g.json'))
    ap.add_argument('--mode',choices=['smoke','formal'],default='smoke');ap.add_argument('--case',action='append',choices=list(CASE_ROWS))
    ap.add_argument('--output',default='/dev/shm/nic_stress_suite/controller');ap.add_argument('--run');ap.add_argument('--streams',type=int);ap.add_argument('--resume-token')
    args=ap.parse_args();cfg=json.loads(pathlib.Path(args.profile).read_text(encoding='utf-8'))
    if args.action=='plan':print(json.dumps(plan(cfg,args.mode),indent=2));return 0
    if args.action=='status':
        if not args.run:ap.error('--run required')
        for name in ('completion.json','summary.json'):
            p=pathlib.Path(args.run)/name
            if p.exists():print(p.read_text())
        return 0
    if args.action=='resume':
        if not args.run:ap.error('--run required')
        old=json.loads((pathlib.Path(args.run)/'manifest.json').read_text());args.resume_token=old['token'];args.mode=old['mode'];args.output=str(pathlib.Path(args.run).parent)
    # Lock package target set across smoke/formal/controller processes.
    lock=pathlib.Path(cfg.get('lock_path','/dev/shm/nic_stress_suite/target.lock'));lock.parent.mkdir(parents=True,exist_ok=True)
    with lock.open('a+') as f:
        try:fcntl.flock(f.fileno(),fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError:raise Blocked('Another NIC runner owns these targets')
        if args.action=='precheck':
            output=pathlib.Path(args.output)/('PRECHECK_'+datetime.datetime.now().strftime('%Y%m%d_%H%M%S'));output.mkdir(parents=True)
            eps={r:Endpoint(h,h.get('package',str(pathlib.Path(__file__).parent))) for r,h in cfg['hosts'].items()};checks(cfg,eps,output);print(str(output));return 0
        if args.action=='tune':
            args.mode='smoke';args.case=args.case or ['physical'];results=[]
            for streams in cfg.get('tuning_candidates',[1,2,4,8]):
                args.streams=streams;runner=Runner(cfg,args);rc=runner.run();results.append({'streams':streams,'exit_code':rc,'run':str(runner.output)})
            print(json.dumps(results));return 0 if any(x['exit_code']==0 for x in results) else 2
        return Runner(cfg,args).run()

if __name__=='__main__':
    signal.signal(signal.SIGTERM,lambda *_:(_ for _ in ()).throw(KeyboardInterrupt()))
    try:sys.exit(main())
    except KeyboardInterrupt:print('Interrupted; only owned NIC workers are stopped by cleanup.',flush=True);sys.exit(130)
    except Exception as e:print('ERROR',str(e),flush=True);traceback.print_exc();sys.exit(2)
