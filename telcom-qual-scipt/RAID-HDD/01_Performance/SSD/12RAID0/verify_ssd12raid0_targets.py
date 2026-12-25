#!/usr/bin/env python3
"""Verify twelve independent single-disk RAID0 virtual drives and capture per-member vendor evidence."""
from pathlib import Path
import datetime,json,re,subprocess,sys
root=Path('/root/raidprof');dest=Path(sys.argv[1]);after='--after' in sys.argv
m=json.loads((root/'ssd12raid0_targets_20261104.json').read_text())
def call(args):
    p=subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,universal_newlines=True,cwd='/opt/ps3/ps3cli')
    assert p.returncode==0,(args,p.stdout)
    if args[0]=='ps3cli':assert not re.search(r'Status\s*=\s*Failure',p.stdout),p.stdout
    return p.stdout
assert call(['dmidecode','-s','system-serial-number']).strip()==m['machine_serial']
if not after:
    assert subprocess.run(['pgrep','-x','fio'],stdout=subprocess.DEVNULL).returncode==1,'An fio workload is already running'
    for proc in Path('/proc').iterdir():
        if not proc.name.isdigit():continue
        try:
            exe=proc.joinpath('exe').resolve().name
            cmd=proc.joinpath('cmdline').read_bytes().replace(b'\0',b' ').decode(errors='replace')
        except (FileNotFoundError,PermissionError):continue
        assert not (exe in ('bash','sh') and re.search(r'/hdd_fio_test\.sh(?: |$)',cmd)),'Existing test driver: '+cmd
    raw=call(['bash','-c','source /root/raidprof/ssd_12raid0_fio_test.conf; printf "%s\\n" "$SSD_PRECONDITION" "${MULTI_DISKS[@]}"'])
    lines=raw.splitlines();assert lines[0]=='1' and lines[1:]==[r['device'] for r in m['targets']]
block={ '/dev/'+d['name']:d for d in json.loads(call(['lsblk','-Jbd','-o','NAME,TYPE,SIZE,MODEL,SERIAL']))['blockdevices'] }
rootdev=call(['findmnt','-n','-o','SOURCE','/']).strip()
osnames=[l.split()[0] for l in call(['lsblk','-s','-nr','-o','NAME,TYPE',rootdev]).splitlines() if l.split()[1]=='disk']
assert len(osnames)==1 and '/dev/'+osnames[0]==m['os_disk'] and block[m['os_disk']]['serial']==m['os_serial']
vd=call(['ps3cli','/c1/vall','show','all']);sections=re.split(r'^\s*/c1/v(\d+):\s*$',vd,flags=re.M)
byvd={int(sections[i]):sections[i+1] for i in range(1,len(sections),2)}
assert set(byvd)==set(range(12))
pd=call(['ps3cli','/c1/e65/sall','show','all']);parts=re.split(r'^\s*Drive /c1/e65/s(\d+):\s*$',pd,flags=re.M)
byslot={int(parts[i]):parts[i+1] for i in range(1,len(parts),2)}
dest.mkdir(parents=True,exist_ok=False)
(dest/'vd_all.txt').write_text(vd);(dest/'pd_all.txt').write_text(pd)
for r in m['targets']:
    d=block[r['device']];assert d['serial']==r['serial'] and int(d['size'])==r['size_bytes'] and r['device']!=m['os_disk']
    body=byvd[r['vd']]
    row=re.search(r'^\s*\|\d+/\d+\s*\|([^|]+)\|([^|]+)\|',body,re.M)
    assert row and row.group(1).strip()==r['raid'] and row.group(2).strip()=='Optl'
    assert re.search(r'OS Drive Name\s*=\s*'+re.escape(r['device'])+r'\s*$',body,re.M)
    assert re.search(r'SCSI NAA ID\s*=\s*'+re.escape(r['naa'])+r'\s*$',body,re.M)
    members=[int(s) for s in re.findall(r'^\s*\|65:(\d+)\s*\|\d+\s*\|\s*Online\s*\|',body,re.M)];assert members==r['slots']
    for line in call(['lsblk','-nrpo','NAME,TYPE,MOUNTPOINT',r['device']]).splitlines():
        f=line.split();assert len(f)==2 and f[1] in ('disk','part'),'Mounted/active test target: '+line
        assert not list((Path('/sys/class/block')/Path(f[0]).name/'holders').iterdir())
    for member in r['members']:
        assert re.search(r'^\s*SN\s*=\s*'+re.escape(member['serial'])+r'\s*$',byslot[member['slot']],re.M)
        smart=call(['ps3cli','/c1/e65/s'+str(member['slot']),'show','smart'])
        (dest/(member['serial']+'_smart_vendor.txt')).write_text(smart)
    print('VERIFIED /c1/v%d %s %s SERIAL=%s MEMBERS=%s'%(r['vd'],r['raid'],r['device'],r['serial'],r['slots']),flush=True)
for op in ['bgi','init','autobgi']:
    text=call(['ps3cli','/c1/vall','show',op]);(dest/(op+'.txt')).write_text(text)
    if not after and op in ('bgi','init'):assert text.count('Not in Progress')==12,text
for name,args in [('lsblk.txt',['lsblk','-o','NAME,TYPE,SIZE,MODEL,SERIAL,HCTL,MOUNTPOINT']),('lsscsi.txt',['lsscsi']),('dmesg.txt',['dmesg','-T']),('journal_kernel.txt',['journalctl','-k','-b','--no-pager','-o','short-iso']),('boot_id.txt',['cat','/proc/sys/kernel/random/boot_id'])]:
    (dest/name).write_text(call(args))
(dest/'targets.json').write_text(json.dumps(m,indent=2));(dest/'timestamp.txt').write_text(datetime.datetime.now().isoformat()+'\n')
print('BOUNDARY_SNAPSHOT='+str(dest))
