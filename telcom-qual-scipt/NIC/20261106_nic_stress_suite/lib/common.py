import datetime, json, os, pathlib, subprocess, time,io,zipfile,base64,hashlib

def now():
    return datetime.datetime.now().astimezone().isoformat(timespec='seconds')

def write_json(path, value):
    path=pathlib.Path(path); path.parent.mkdir(parents=True,exist_ok=True)
    tmp=path.with_name(path.name+'.tmp.'+str(os.getpid()))
    tmp.write_text(json.dumps(value,ensure_ascii=False,indent=2),encoding='utf-8');os.replace(str(tmp),str(path))

def command(argv, timeout=20):
    try:
        p=subprocess.run(argv,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=timeout,encoding='utf-8',errors='replace')
        return {'argv':argv,'exit_code':p.returncode,'output':p.stdout}
    except (OSError,subprocess.TimeoutExpired) as e:
        return {'argv':argv,'exit_code':-1,'output':str(e)}

def run_path(req):
    p=pathlib.Path(req['run_dir']);token=req['token']
    if not p.is_absolute() or not token or token not in str(p):raise ValueError('Run path must contain ownership token')
    p.mkdir(parents=True,exist_ok=True);return p

def link_rows():
    r=command(['ip','-j','address','show'])
    if r['exit_code']:raise RuntimeError(r)
    return json.loads(r['output'])

def network_prepare(req):
    p=run_path(req);statefile=p/'network_state.json'
    if statefile.exists():raise RuntimeError('Network state already exists; restore before retry')
    links={r['ifname']:r for r in link_rows()};state={'token':req['token'],'interfaces':{},'mutations':[]}
    management=set(req.get('management_interfaces',[]))
    routes=command(['ip','-j','route','show','default'])
    if routes['exit_code']==0:management.update(x.get('dev') for x in json.loads(routes['output']))
    for port in req['ports']:
        name=port['iface'];row=links[name]
        if name in management or row.get('master'):raise RuntimeError('Protected management/master interface: '+name)
        expected=port.get('expected_mac')
        if expected and row['address'].lower()!=expected.lower():raise RuntimeError('MAC identity mismatch '+name)
        existing=[a for a in row.get('addr_info',[]) if a['family']=='inet']
        if existing:raise RuntimeError('Existing IPv4 configuration on '+name)
        state['interfaces'][name]={'mtu':row['mtu'],'up':'UP' in row['flags'],'address':port['address']}
    write_json(statefile,state)
    for port in req['ports']:
        for argv in (['ip','link','set','dev',port['iface'],'up'],['ip','address','add',port['address'],'dev',port['iface']]):
            state['mutations'].append(argv);write_json(statefile,state)
            result=command(argv)
            if result['exit_code']:raise RuntimeError(result)
    return {'status':'READY','state':state,'links':link_rows()}

def network_restore(req):
    p=run_path(req);f=p/'network_state.json'
    if not f.exists():return {'status':'RESTORED','changes':[]}
    s=json.loads(f.read_text());assert s['token']==req['token'];changes=[];errors=[]
    current={r['ifname']:r for r in link_rows()}
    for name,old in s['interfaces'].items():
        addr=old['address'].split('/')[0]
        if any(a.get('local')==addr for a in current[name].get('addr_info',[])):
            changes.append(command(['ip','address','del',old['address'],'dev',name]))
        changes.append(command(['ip','link','set','dev',name,'mtu',str(old['mtu'])]))
        changes.append(command(['ip','link','set','dev',name,'up' if old['up'] else 'down']))
    errors=[r for r in changes if r['exit_code']]
    result={'status':'RESTORED' if not errors else 'RESTORE_FAILED','changes':changes,'errors':errors}
    write_json(p/'network_restored.json',result);return result

def connectivity(req):
    results=[]
    for pair in req['pairs']:
        results.append(command(['ping','-n','-I',pair['iface'],'-c','4','-W','2',pair['peer_ip']],timeout=15))
        if results[-1]['exit_code'] or ' 0% packet loss' not in results[-1]['output']:raise RuntimeError(results[-1])
        if pair.get('peer_mac'):
            n=command(['ip','-j','neigh','show','to',pair['peer_ip'],'dev',pair['iface']]);results.append(n)
            entries=json.loads(n['output'])
            if not any(x.get('lladdr','').lower()==pair['peer_mac'].lower() for x in entries):raise RuntimeError('Peer MAC mismatch '+pair['iface'])
    return {'status':'CONNECTED','results':results}

def firewall_prepare(req):
    p=run_path(req);state={'token':req['token'],'rules':[]};write_json(p/'firewall_state.json',state)
    if command(['systemctl','is-active','firewalld'])['exit_code']:
        return {'status':'READY','firewalld':'inactive','rules':[]}
    for pair in req['pairs']:
        zr=command(['firewall-cmd','--get-zone-of-interface='+pair['iface']]);zone=zr['output'].strip()
        if zr['exit_code'] or not zone or zone=='no zone':zone=command(['firewall-cmd','--get-default-zone'])['output'].strip()
        family=pair.get('family','ipv4')
        if family not in ('ipv4','ipv6'):raise ValueError('Invalid firewall address family')
        rule='rule family="'+family+'" source address="'+pair['peer_ip']+('/128' if family=='ipv6' else '/32')+'" port port="'+str(pair['port'])+'" protocol="tcp" accept'
        query=command(['firewall-cmd','--zone='+zone,'--query-rich-rule='+rule])
        if query['exit_code']==0:continue
        item={'zone':zone,'rule':rule};state['rules'].append(item);write_json(p/'firewall_state.json',state)
        r=command(['firewall-cmd','--zone='+zone,'--add-rich-rule='+rule,'--timeout='+str(int(req.get('duration_seconds',30))+300)])
        if r['exit_code']:raise RuntimeError(r)
    return {'status':'READY','rules':state['rules']}

def firewall_restore(req):
    p=run_path(req);f=p/'firewall_state.json';changes=[]
    if f.exists():
        state=json.loads(f.read_text());assert state['token']==req['token']
        for item in state['rules']:
            query=command(['firewall-cmd','--zone='+item['zone'],'--query-rich-rule='+item['rule']])
            if query['exit_code']==0:changes.append(command(['firewall-cmd','--zone='+item['zone'],'--remove-rich-rule='+item['rule']]))
            elif query['exit_code']!=1:changes.append(query)
    return {'status':'RESTORED' if all(x['exit_code']==0 for x in changes) else 'RESTORE_FAILED','changes':changes}


def archive(req):
    p=run_path(req);buf=io.BytesIO();manifest=[]
    with zipfile.ZipFile(buf,'w',zipfile.ZIP_DEFLATED,compresslevel=1) as z:
        for f in sorted(p.rglob('*')):
            if not f.is_file() or f.is_symlink() or '.tmp.' in f.name:continue
            data=f.read_bytes();name=f.relative_to(p).as_posix();z.writestr(name,data)
            manifest.append({'file':name,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest()})
    data=buf.getvalue()
    return {'status':'ARCHIVED','sha256':hashlib.sha256(data).hexdigest(),'files':manifest,'zip_base64':base64.b64encode(data).decode('ascii')}
