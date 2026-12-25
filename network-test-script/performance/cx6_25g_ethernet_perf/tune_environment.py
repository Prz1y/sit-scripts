#!/usr/bin/env python3
"""Snapshot, apply and restore the explicitly selected NIC tuning controls."""
import argparse, datetime, json, pathlib, re, subprocess, os

PORTS=('ens2f0np0','ens2f1np1','ens5f0np0','ens5f1np1')
ROOT=pathlib.Path(os.environ['CX6_TUNING_STATE_DIR'])
ROOT.mkdir(exist_ok=True)

def call(args, check=True):
    p=subprocess.run(args,text=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    record=dict(time=datetime.datetime.now().isoformat(),command=args,exit=p.returncode,stdout=p.stdout,stderr=p.stderr)
    with (ROOT/'operations.jsonl').open('a') as f: f.write(json.dumps(record)+'\n')
    if check and p.returncode: raise RuntimeError(record)
    return p.stdout

def idle():
    for name in ('fio','netperf','netserver','iperf','iperf3'):
        if subprocess.run(['pgrep','-x',name],stdout=subprocess.DEVNULL).returncode==0:
            raise RuntimeError('Active workload: '+name)
    assert 'cx6perf_' not in call(['ip','netns','list'])

def rss(port):
    text=call(['ethtool','-x',port])
    table=[]
    for row in text.splitlines():
        if re.match(r'^\s*\d+:\s+\d',row): table += list(map(int,row.split(':',1)[1].split()))
    key=re.search(r'RSS hash key:\s*\n([^\n]+)',text).group(1).strip()
    functions=text.split('RSS hash function:',1)[1]
    function=re.search(r'^\s*(\S+):\s+on',functions,re.M).group(1)
    return dict(raw=text,table=table,key=key,function=function)

def channels(port):
    text=call(['ethtool','-l',port]); part=text.split('Current hardware settings:',1)[1]
    return int(re.search(r'Combined:\s*(\d+)',part).group(1))

def coal(port):
    text=call(['ethtool','-c',port]); adaptive=re.search(r'Adaptive RX:\s*(on|off)\s+TX:\s*(on|off)',text)
    values={'adaptive-rx':adaptive.group(1),'adaptive-tx':adaptive.group(2)}
    for field in ('rx-usecs','rx-frames','tx-usecs','tx-frames'):
        m=re.search(r'^'+field+r':\s*(\d+)',text,re.M)
        if m: values[field]=m.group(1)
    return values

def rings(port):
    text=call(['ethtool','-g',port]).split('Current hardware settings:',1)[1]
    return {field.lower():re.search(r'^'+field+r':\s*(\d+)',text,re.M).group(1) for field in ('RX','TX')}

def irq_state(port):
    names={}
    for row in pathlib.Path('/proc/interrupts').read_text().splitlines():
        if re.match(r'^\s*\d+:',row): names[row.split(':',1)[0].strip()]=row.split()[-1]
    return {p.name:dict(name=names.get(p.name,''),affinity=pathlib.Path('/proc/irq',p.name,'smp_affinity_list').read_text().strip()) for p in pathlib.Path('/sys/class/net',port,'device/msi_irqs').iterdir()}

def queue_state(port):
    result={}
    for q in pathlib.Path('/sys/class/net',port,'queues').iterdir():
        for name in ('rps_cpus','rps_flow_cnt','xps_cpus','xps_rxqs'):
            path=q/name
            if path.exists(): result[str(path)]=path.read_text().strip()
    return result

def reset_default_qdiscs():
    # Resizing mlx5 channels can recreate leaves using the kernel's default
    # pfifo_fast, even when the original interfaces used default fq_codel.
    previous=call(['sysctl','-n','net.core.default_qdisc']).strip()
    try:
        call(['sysctl','-w','net.core.default_qdisc=fq_codel'])
        for port in PORTS:
            # Default mq has handle 0 and cannot be deleted directly. Install
            # an owned temporary root, then delete it to recreate defaults.
            call(['tc','qdisc','replace','dev',port,'root','handle','f100:','mq'])
            call(['tc','qdisc','del','dev',port,'root'])
    finally:
        call(['sysctl','-w','net.core.default_qdisc='+previous])

def apply_xps():
    idle()
    cpu_sets={'ens2f0np0':list(range(16,24))+list(range(32,48)),
              'ens2f1np1':list(range(64,72))+list(range(80,96)),
              'ens5f0np0':list(range(144,160))+list(range(168,176)),
              'ens5f1np1':list(range(96,112))+list(range(120,128))}
    verified={}
    for port,cpus in cpu_sets.items():
        assert channels(port)>=len(cpus)
        queues=pathlib.Path('/sys/class/net',port,'queues')
        def write(path,value):
            call(['sh','-c','printf "%s\\n" "$1" > "$2"','xps',value,str(path)])
        for q in queues.glob('tx-*'):
            for field in ('xps_cpus','xps_rxqs'):
                p=q/field
                if p.exists() and int(p.read_text().strip().replace(',',''),16):write(p,'0')
        mapping=[]
        for index,cpu in enumerate(cpus):
            value=(1<<cpu)|(1<<(cpu+192))
            h=format(value,'096x');mask=','.join(h[i:i+8] for i in range(0,len(h),8))
            p=queues/('tx-'+str(index))/'xps_cpus';write(p,mask)
            actual=int(p.read_text().strip().replace(',',''),16);assert actual==value
            mapping.append(dict(queue=index,cpu=cpu,mask=mask))
        verified[port]=mapping
    print(json.dumps(dict(verified=True,mapping=verified)))

def private_flag(port):
    text=call(['ethtool','--show-priv-flags',port])
    return re.search(r'^rx_cqe_compress\s*:\s*(on|off)',text,re.M).group(1)

def snapshot():
    idle(); target=ROOT/'baseline.json'
    assert not target.exists(), 'Baseline already exists; use a new run folder.'
    state=dict(serial=pathlib.Path('/sys/class/dmi/id/product_serial').read_text().strip(),
               boot_id=pathlib.Path('/proc/sys/kernel/random/boot_id').read_text().strip(),
               irqbalance_active=subprocess.run(['systemctl','is-active','--quiet','irqbalance']).returncode==0,
               governor={str(p):p.read_text().strip() for p in pathlib.Path('/sys/devices/system/cpu').glob('cpu*/cpufreq/scaling_governor')},
               numa_balancing=call(['sysctl','-n','kernel.numa_balancing']).strip(),ports={})
    assert state['serial'] in ('9800221307767056','9800221307646720')
    for port in PORTS:
        count=channels(port); r=rss(port)
        assert r['table']==[i%count for i in range(len(r['table']))], 'Non-default RSS needs exact restoration support'
        assert not re.search(r'^Filter:',call(['ethtool','-n',port]),re.M), 'Existing steering filters'
        qdisc=json.loads(call(['tc','-j','qdisc','show','dev',port]))
        assert all(q['kind'] in ('mq','fq_codel') for q in qdisc), 'Custom qdisc'
        state['ports'][port]=dict(rx_cqe_compress=private_flag(port),channels=count,rss=r,coal=coal(port),rings=rings(port),irqs=irq_state(port),queues=queue_state(port),qdisc=qdisc)
    target.write_text(json.dumps(state,indent=2)+'\n')
    print(json.dumps(dict(snapshot=str(target),serial=state['serial'],governors=sorted(set(state['governor'].values())),channels={p:v['channels'] for p,v in state['ports'].items()})))

def apply(count,usecs):
    idle(); baseline=json.loads((ROOT/'baseline.json').read_text())
    assert baseline['boot_id']==pathlib.Path('/proc/sys/kernel/random/boot_id').read_text().strip()
    call(['systemctl','stop','irqbalance'])
    readings={}
    for port in PORTS:
        if args.cqe_compress >= 0 and private_flag(port) != ('on' if args.cqe_compress else 'off'):
            call(['ethtool','--set-priv-flags',port,'rx_cqe_compress','on' if args.cqe_compress else 'off'])
        current=channels(port)
        # Explicit RSS tables must fit the new queue range before shrinking.
        if current>count: call(['ethtool','-X',port,'equal',str(count)])
        if current!=count: call(['ethtool','-L',port,'combined',str(count)])
        # Rebuild RSS before the runner installs its owned per-source filters.
        call(['ethtool','-X',port,'equal',str(count)])
        # This driver resets the DIM profile when adaptive mode is changed.
        # Write the requested fixed values only after that transition completes.
        call(['ethtool','-C',port,'adaptive-rx','on' if usecs<0 else 'off'])
        if usecs>=0: call(['ethtool','-C',port,'rx-usecs',str(usecs),'rx-frames','128'])
        readings[port]=dict(rx_cqe_compress=private_flag(port),channels=channels(port),coal=coal(port),rss=rss(port))
        assert readings[port]['channels']==count
        if usecs>=0: assert readings[port]['coal']['adaptive-rx']=='off' and readings[port]['coal']['rx-usecs']==str(usecs)
    reset_default_qdiscs()
    target=ROOT/('applied_'+datetime.datetime.now().strftime('%Y%m%d_%H%M%S_%f')+'.json')
    target.write_text(json.dumps(readings,indent=2)+'\n')
    print(json.dumps(dict(applied=str(target),channels=count,rx_usecs=usecs)))

def restore():
    idle(); baseline=json.loads((ROOT/'baseline.json').read_text()); mismatch=[]
    assert baseline['boot_id']==pathlib.Path('/proc/sys/kernel/random/boot_id').read_text().strip()
    call(['systemctl','stop','irqbalance'])
    for port,old in baseline['ports'].items():
        if private_flag(port)!=old['rx_cqe_compress']: call(['ethtool','--set-priv-flags',port,'rx_cqe_compress',old['rx_cqe_compress']])
        if channels(port)!=old['channels']: call(['ethtool','-L',port,'combined',str(old['channels'])])
    reset_default_qdiscs()
    for port,old in baseline['ports'].items():
        call(['ethtool','-X',port,'equal',str(old['channels']),'hkey',old['rss']['key'],'hfunc',old['rss']['function']])
        call(['ethtool','-G',port,'rx',old['rings']['rx'],'tx',old['rings']['tx']])
        args=['ethtool','-C',port]
        for k,v in old['coal'].items(): args += [k,v]
        call(args)
        for path,value in old['queues'].items(): pathlib.Path(path).write_text(value+'\n')
        now_irqs=irq_state(port); byname={v['name']:k for k,v in now_irqs.items()}
        for number,v in old['irqs'].items():
            selected=byname.get(v['name'],number)
            pathlib.Path('/proc/irq',selected,'smp_affinity_list').write_text(v['affinity']+'\n')
            if pathlib.Path('/proc/irq',selected,'smp_affinity_list').read_text().strip()!=v['affinity']: mismatch.append(port+':IRQ:'+selected)
        if channels(port)!=old['channels']: mismatch.append(port+':channels')
        if private_flag(port)!=old['rx_cqe_compress']: mismatch.append(port+':rx_cqe_compress')
        if coal(port)!=old['coal']: mismatch.append(port+':coal')
        if rss(port)!=old['rss']: mismatch.append(port+':rss')
        if rings(port)!=old['rings']: mismatch.append(port+':rings')
        if queue_state(port)!=old['queues']: mismatch.append(port+':queues')
        simplify=lambda values: sorted((q['kind'],q.get('parent',''),q['handle'],json.dumps(q.get('options',{}),sort_keys=True)) for q in values)
        if simplify(json.loads(call(['tc','-j','qdisc','show','dev',port])))!=simplify(old['qdisc']): mismatch.append(port+':qdisc')
    if baseline['irqbalance_active']: call(['systemctl','start','irqbalance'])
    target=ROOT/('restoration_'+datetime.datetime.now().strftime('%Y%m%d_%H%M%S_%f')+'.json')
    target.write_text(json.dumps(dict(mismatch=mismatch,verified=not mismatch),indent=2)+'\n')
    print(json.dumps(dict(restored=not mismatch,mismatch=mismatch,record=str(target))))
    assert not mismatch, mismatch

parser=argparse.ArgumentParser(); parser.add_argument('action',choices=('snapshot','apply','restore','xps')); parser.add_argument('--channels',type=int,default=16); parser.add_argument('--rx-usecs',type=int,default=-1)
parser.add_argument('--cqe-compress',type=int,default=-1)
args=parser.parse_args()
if args.action=='snapshot': snapshot()
elif args.action=='apply': apply(args.channels,args.rx_usecs)
elif args.action=='xps': apply_xps()
else: restore()
