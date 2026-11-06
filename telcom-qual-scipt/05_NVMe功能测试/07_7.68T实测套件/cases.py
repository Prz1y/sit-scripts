#!/usr/bin/env python3
"""Reuse the validated 6.4TB case commands with live SN/BDF resolution."""
from pathlib import Path
import os,sys,json,subprocess,time,datetime,shlex,re
BASE=Path(__file__).resolve().parent
TARGETS={'100301026269100001':'0000:6d:00.0','100301026269100003':'0000:6e:00.0','100301026269100004':'0000:a9:00.0','100301026269100002':'0000:aa:00.0'}
seq=0
def now():return datetime.datetime.now().astimezone().isoformat(timespec='seconds')
def capture(directory,label,args,check=True,timeout=660):
    global seq
    directory.mkdir(parents=True,exist_ok=True);seq+=1
    prefix=directory/(f'{seq:04d}_'+label)
    start=now();clock=time.monotonic()
    p=subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=timeout)
    seconds=time.monotonic()-clock
    prefix.with_suffix('.stdout.log').write_bytes(p.stdout);prefix.with_suffix('.stderr.log').write_bytes(p.stderr)
    prefix.with_suffix('.meta.json').write_text(json.dumps({'command':shlex.join(args),'start':start,'end':now(),'exit_code':p.returncode,'seconds':seconds},indent=2))
    if check and p.returncode:raise RuntimeError(f'{label}: exit {p.returncode}: {p.stderr.decode(errors="replace")[:300]}')
    return p,seconds
def mapping():
    found={}
    for d in Path('/sys/class/nvme').glob('nvme*'):
        sn=(d/'serial').read_text().strip()
        if sn not in TARGETS:raise RuntimeError('Unexpected NVMe controller: '+sn)
        assert (d/'model').read_text().strip()=='CTC CTCU43A217T600'
        assert (d/'device').resolve().name==TARGETS[sn],(sn,(d/'device').resolve().name)
        assert (d/'state').read_text().strip()=='live'
        node=Path('/dev')/(d.name+'n1');assert node.is_block_device()
        found[sn]=(str(Path('/dev')/d.name),str(node))
    assert set(found)==set(TARGETS),found
    return found
def idle():
    mapping()
    mounts=subprocess.check_output(['findmnt','-rn','-o','SOURCE,TARGET'],text=True)
    assert not re.search(r'/dev/nvme',mounts),'Mounted NVMe target'
    assert not re.search(r'nvme',subprocess.check_output(['pvs','--noheadings','-o','pv_name'],text=True))
    for d in Path('/sys/block').glob('nvme*n1'):
        assert not list((d/'holders').iterdir()),'Target has a holder'
    workloads=subprocess.check_output(['ps','-eo','comm='],text=True).splitlines()
    assert not any(x.strip() in ['fio','spdk_nvme_perf','iperf','iperf3','netperf','stress','stress-ng'] for x in workloads),'Workload active'
def finish(r,records):
    data={'case':r,'start_scope':'Four specified CTC 7.68TB drives','finished':now(),'result':'P','records':records}
    (BASE/f'R{r:03d}'/'result.json').write_text(json.dumps(data,indent=2))
    print(f'R{r:03d} PASS records={len(records)}',flush=True)
def basic():
    idle()
    for r,command in [(89,'fw-log'),(90,'list'),(92,'id-ctrl'),(95,'smart-log'),(93,'reset')]:
        folder=BASE/f'R{r:03d}';records=[]
        if command=='list':
            p,_=capture(folder,'nvme_list',['nvme','list','-o','json']);data=json.loads(p.stdout)
            assert {x['SerialNumber'].strip() for x in data['Devices']}==set(TARGETS)
            for sn in TARGETS:records.append({'sn':sn,'present':True})
        else:
            for sn in TARGETS:
                ctrl,node=mapping()[sn];args=['nvme',command,ctrl]
                if command!='reset':args+=['-o','json']
                p,seconds=capture(folder/sn,command,args)
                if command=='id-ctrl':
                    data=json.loads(p.stdout);assert data['sn'].strip()==sn and data['fr'].strip()=='U4A00004'
                elif command=='smart-log':
                    data=json.loads(p.stdout);assert data['critical_warning']==0 and data['media_errors']==0
                elif command=='reset':
                    for attempt in range(60):
                        try:mapping();break
                        except (AssertionError,FileNotFoundError):time.sleep(1)
                    else:raise RuntimeError('Reset recovery timed out')
                    capture(folder/sn,'after_list',['nvme','list'])
                records.append({'sn':sn,'exit_code':p.returncode,'seconds':seconds})
        finish(r,records)
def formats():
    idle();records=[];folder=BASE/'R091'
    for sn in TARGETS:
        d=folder/sn
        ctrl,node=mapping()[sn]
        info=json.loads(capture(d,'id_ctrl_before',['nvme','id-ctrl',ctrl,'-o','json'])[0].stdout)
        ns=json.loads(capture(d,'id_ns_before',['nvme','id-ns',node,'-o','json'])[0].stdout)
        allocated=capture(d,'allocated_namespaces',['nvme','list-ns',ctrl,'-a'])[0].stdout.decode()
        assert re.fullmatch(r'\s*\[\s*0\]:0x1\s*',allocated),allocated
        for mode in ['controller_namespace','namespace_node']:
            for ses in [0,1]:
                idle();ctrl,node=mapping()[sn]
                args=['nvme','format',ctrl,'-n','1','-s',str(ses)] if mode=='controller_namespace' else ['nvme','format',node,'-s',str(ses)]
                p,seconds=capture(d,f'{mode}_ses{ses}',args)
                after=json.loads(capture(d,f'{mode}_ses{ses}_id_ns',['nvme','id-ns',mapping()[sn][1],'-o','json'])[0].stdout)
                assert after['flbas']==ns['flbas'],'Sector format changed'
                records.append({'sn':sn,'mode':mode,'ses':ses,'exit_code':p.returncode,'seconds':seconds})
        capture(d,'refresh_partition_table',['blockdev','--rereadpt',mapping()[sn][1]],check=False)
    finish(91,records)
def erase():
    idle();records=[];folder=BASE/'R116';pattern=bytes((i*37+11)%256 for i in range(4096));offset=2048*512
    for sn in TARGETS:
        idle();ctrl,node=mapping()[sn];d=folder/sn;d.mkdir(parents=True,exist_ok=True)
        seed_code="import os;f=os.open(%r,os.O_WRONLY);os.lseek(f,%d,0);print('bytes_written',os.write(f,bytes((i*37+11)%%256 for i in range(4096))));os.fsync(f);os.close(f)"%(node,offset)
        capture(d,'seed_pattern',['python3','-c',seed_code])
        read=['dd','if='+node,'bs=512','skip=2048','count=8','status=none']
        before,_=capture(d,'seed_readback',read);assert before.stdout==pattern
        p,seconds=capture(d,'secure_erase',['nvme','format',node,'-s','1'])
        after,_=capture(d,'erased_readback',read);assert after.stdout==bytes(4096)
        assert seconds<=600,seconds
        mapping();capture(d,'smart_after',['nvme','smart-log',ctrl])
        records.append({'sn':sn,'lba_start':2048,'lba_count':8,'zero_after':True,'exit_code':p.returncode,'seconds':seconds})
    finish(116,records)
if __name__=='__main__':
    action=sys.argv[1]
    try:
        {'basic':basic,'format':formats,'erase':erase}[action]()
    except Exception as e:
        (BASE/f'STOP_{action}.txt').write_text(now()+' '+repr(e));raise
