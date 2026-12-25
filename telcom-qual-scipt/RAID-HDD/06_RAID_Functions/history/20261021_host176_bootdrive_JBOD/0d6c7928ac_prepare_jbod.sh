#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_bootdrive_jbod_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /v11 show all > gate_v11.txt
ps3cli /c1 /e65 /s15 show all > gate_s15.txt
ps3cli /c1 show all > gate_controller.txt
python3 - <<'PY'
import pathlib,re,subprocess,json
s=pathlib.Path('gate_v11.txt').read_text(); p=pathlib.Path('gate_s15.txt').read_text();c=pathlib.Path('gate_controller.txt').read_text()
assert 'P02010060AS14347' in c and '0000:41:00.1' in c
assert re.search(r'\|11/11\s*\|RAID0\s*\|Optl',s)
assert re.search(r'Number of Drives per Span\s*=\s*1\b',s)
assert '221e0001556feb99' in s and re.search(r'\|65:15\s*\|18\s*\|Online',s)
assert re.search(r'SN\s*=\s*69HV1E3E\b',p)
dev=re.search(r'OS Drive Name\s*=\s*(/dev/\S+)',s).group(1)
assert dev!='/dev/sda'
a=json.loads(subprocess.check_output(['lsblk','-J','-p','-o','NAME,TYPE,MOUNTPOINT',dev]))
def check(n):
    assert not n.get('mountpoint'),n
    assert not list((pathlib.Path('/sys/class/block')/pathlib.Path(n['name']).name/'holders').glob('*')),n
    for child in n.get('children',[]):check(child)
for n in a['blockdevices']:check(n)
for name in ['fio','dd','badblocks','stress-ng']:
    assert subprocess.run(['pgrep','-x',name],stdout=subprocess.DEVNULL).returncode==1,name
print('RESOLVED_TARGET: /c1/v11 -> /c1/e65/s15 SN=69HV1E3E '+dev+'; OS /dev/sda excluded')
PY
set -x
date -Is
ps3cli /c1 /v11 set bootdrive=off
ps3cli /c1 show bootdrive
ps3cli /c1 /v11 del
ps3cli /c1 /e65 /s15 set jbod
ps3cli /c1 /e65 /s15 show all | tee jbod_prepared.txt
ps3cli /c1 /vall show | tee vds_prepared.txt
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL
