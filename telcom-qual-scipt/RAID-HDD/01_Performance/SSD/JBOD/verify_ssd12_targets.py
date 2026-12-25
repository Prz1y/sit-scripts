#!/usr/bin/env python3
"""Verify the recorded 12 SSD targets and capture the formal test boundary."""
from pathlib import Path
import datetime,json,subprocess,sys
root=Path('/root/raidprof');dest=Path(sys.argv[1]);after='--after' in sys.argv
mapping=json.loads(Path((root/'active_mapping.path').read_text().strip()).read_text())
conf_devices=subprocess.check_output(['bash','-c','source /root/raidprof/ssd_fio_test.conf; printf "%s\\n" "${MULTI_DISKS[@]}"'],universal_newlines=True).splitlines()
expected=mapping['targets']
assert len(expected)==12 and conf_devices==[r['device'] for r in expected]
assert subprocess.check_output(['dmidecode','-s','system-serial-number'],universal_newlines=True).strip()=='QMR805KC0006A'
if not after:
    p=subprocess.run(['pgrep','-af',r'(^|/)(fio|hdd_fio_test.sh|stress|stress-ng|badblocks)( |$)'],stdout=subprocess.PIPE,universal_newlines=True)
    assert p.returncode==1,'Machine occupied: '+p.stdout
blocks=json.loads(subprocess.check_output(['lsblk','-Jbd','-o','NAME,TYPE,SIZE,MODEL,SERIAL,ROTA'],universal_newlines=True))['blockdevices']
byname={'/dev/'+d['name']:d for d in blocks}
rootdev=subprocess.check_output(['findmnt','-n','-o','SOURCE','/'],universal_newlines=True).strip()
anc=subprocess.check_output(['lsblk','-s','-nr','-o','NAME,TYPE',rootdev],universal_newlines=True)
osdisk=[l.split()[0] for l in anc.splitlines() if l.split()[1]=='disk']
assert len(osdisk)==1 and '/dev/'+osdisk[0]==mapping['os_disk']
assert byname[mapping['os_disk']]['serial']==mapping['os_serial']
dest.mkdir(parents=True,exist_ok=False)
for r in expected:
    d=byname[r['device']]
    assert d['serial']==r['serial'] and d['model'].strip()==r['model'] and d['type']=='disk' and not d['rota']
    assert int(d['size'])==r['size_bytes'] and d['serial']!=mapping['os_serial']
    descendants=subprocess.check_output(['lsblk','-nrpo','NAME,TYPE,MOUNTPOINT',r['device']],universal_newlines=True)
    for line in descendants.splitlines():
        parts=line.split();assert len(parts)==2 and parts[1] in ('disk','part'),'Mounted/active target: '+line
        assert not list((Path('/sys/class/block')/Path(parts[0]).name/'holders').iterdir())
    p=subprocess.run(['smartctl','-x','-j',r['device']],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,universal_newlines=True)
    (dest/(r['serial']+'_smart.json')).write_text(p.stdout)
    health=json.loads(p.stdout)
    assert health['serial_number']==r['serial']
    if not after:assert health.get('smart_status',{}).get('passed') is True
    print('VERIFIED slot=65:%s dev=%s SN=%s SMART=%s exit=%d'%(r['slot'],r['device'],r['serial'],health.get('smart_status'),p.returncode),flush=True)
for name,args in [('lsblk.txt',['lsblk','-o','NAME,TYPE,SIZE,MODEL,SERIAL,HCTL,MOUNTPOINT']),('lsscsi.txt',['lsscsi']),('dmesg.txt',['dmesg','-T']),('journal_kernel.txt',['journalctl','-k','-b','--no-pager','-o','short-iso']),('controller.txt',['ps3cli','/call','show']),('boot_id.txt',['cat','/proc/sys/kernel/random/boot_id'])]:
    p=subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,universal_newlines=True,cwd='/opt/ps3/ps3cli')
    (dest/name).write_text(p.stdout+'\nEXIT_CODE='+str(p.returncode)+'\n')
(dest/'targets.json').write_text(json.dumps(mapping,indent=2))
(dest/'timestamp.txt').write_text(datetime.datetime.now().isoformat()+'\n')
print('BOUNDARY_SNAPSHOT='+str(dest))
