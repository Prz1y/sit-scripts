#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_bootdrive_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
cat /proc/sys/kernel/random/boot_id | tee boot_id_after.txt
[[ $(cat boot_id_after.txt) != $(cat boot_id_before.txt) ]]
ps3cli /c1 show bootdrive | tee bootdrive_after.txt
ps3cli /c1 /v11 show all | tee v11_after.txt
ps3cli /c1 /vall show | tee vds_after.txt
ps3cli /c1 /e65 /sall show | tee pds_after.txt
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL
python3 - <<'PY'
import pathlib,re,json
rows=[]
for p in pathlib.Path('/sys/class/scsi_generic').glob('sg*'):
    dev=(p/'device').resolve()
    blocks=[b.name for b in (p/'device/block').glob('*')]
    row=dict(sg=p.name,id=int(p.name[2:]),hctl=dev.name,path=str(dev),blocks=blocks)
    rows.append(row)
rows.sort(key=lambda r:r['id'])
print(json.dumps(rows,indent=2))
card=[r for r in rows if '/0000:41:00.1/' in r['path'] and r['blocks']]
v11=pathlib.Path('v11_after.txt').read_text()
block=re.search(r'OS Drive Name\s*=\s*/dev/(\S+)',v11).group(1)
target=[r for r in card if block in r['blocks']]
assert len(card)==11, ('VD count',len(card))
assert len(target)==1
assert '221e0001556feb99' in v11
assert 'VD:11' in pathlib.Path('bootdrive_after.txt').read_text()
assert target[0]['id']==min(r['id'] for r in card), ('Not first',target,card)
assert rows[0]['blocks']==['sda']
print('PASS: VD11 is first among all 11 controller block devices; '+json.dumps(target[0]))
pathlib.Path('mapping_after.json').write_text(json.dumps(rows,indent=2)+'\n')
PY
findmnt /
journalctl -b -k --no-pager | grep -E 'ps3stor|Attached SCSI disk|\[sd[a-z]+\]' > kernel_mapping_after.txt
ps -eo pid,ppid,comm,args | awk '$3 ~ /^(fio|dd|badblocks|stress|stress-ng)$/ {print}'
date -Is
