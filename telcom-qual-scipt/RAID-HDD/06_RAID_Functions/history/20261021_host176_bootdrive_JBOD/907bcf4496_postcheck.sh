#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_bootdrive_jbod_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
cat /proc/sys/kernel/random/boot_id | tee boot_id_after.txt
[[ $(cat boot_id_after.txt) != $(cat boot_id_before.txt) ]]
ps3cli /c1 show bootdrive | tee bootdrive_after.txt
ps3cli /c1 /e65 /s15 show all | tee s15_after.txt
ps3cli /c1 /vall show | tee vds_after.txt
ps3cli /c1 /e65 /sall show | tee pds_after.txt
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL,WWN
python3 - <<'PY'
import pathlib,re,json,subprocess
rows=[]
for p in pathlib.Path('/sys/class/scsi_generic').glob('sg*'):
    dev=(p/'device').resolve()
    blocks=[b.name for b in (p/'device/block').glob('*')]
    rows.append(dict(sg=p.name,id=int(p.name[2:]),hctl=dev.name,path=str(dev),blocks=blocks))
rows.sort(key=lambda r:r['id'])
print(json.dumps(rows,indent=2))
card=[r for r in rows if '/0000:41:00.1/' in r['path'] and r['blocks']]
disks=json.loads(subprocess.check_output(['lsblk','-J','-d','-o','NAME,SERIAL,WWN']))['blockdevices']
disk=[d for d in disks if (d.get('serial') or '').strip()=='69HV1E3E']
assert len(disk)==1 and disk[0]['wwn'].lower()=='0x5000cca415d9ee7e',disk
block=disk[0]['name']
target=[r for r in card if block in r['blocks']]
assert len(card)==11 and len(target)==1
assert 'PD:65_15' in pathlib.Path('bootdrive_after.txt').read_text()
assert re.search(r'\|65:15\s*\|18\s*\|JBOD',pathlib.Path('s15_after.txt').read_text())
assert target[0]['id']==min(r['id'] for r in card), ('Not first',target,card)
assert rows[0]['blocks']==['sda']
v=pathlib.Path('vds_after.txt').read_text(); p=pathlib.Path('pds_after.txt').read_text()
assert len(re.findall(r'\|\d+/\d+\s*\|RAID[01]\s*\|Optl',v))==10
assert len(re.findall(r'\|65:\d+\s*\|\d+\s*\|Online',p))==11
assert len(re.findall(r'\|65:\d+\s*\|\d+\s*\|JBOD',p))==1
print('PASS: JBOD 65:15 SN=69HV1E3E is first among all 11 controller block devices; '+json.dumps(target[0]))
pathlib.Path('mapping_after.json').write_text(json.dumps(rows,indent=2)+'\n')
PY
findmnt /
journalctl -b -k --no-pager | grep -E 'ps3stor|Attached SCSI disk|\[sd[a-z]+\]' > kernel_mapping_after.txt
ps -eo pid,ppid,comm,args | awk '$3 ~ /^(fio|dd|badblocks|stress|stress-ng)$/ {print}'
date -Is
