#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p ghs
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /v9 show all > ghs/v9_before.txt
ps3cli /c1 /e65 /s13 show all > ghs/s13_before.txt
ps3cli /c1 /v0 show all > ghs/v0_before.txt
ps3cli /c1 show all > ghs/controller_gate.txt
python3 - <<'PY'
import pathlib,re,subprocess,json
s=pathlib.Path('ghs/v9_before.txt').read_text();p=pathlib.Path('ghs/s13_before.txt').read_text();c=pathlib.Path('ghs/controller_gate.txt').read_text()
assert 'P02010060AS14347' in c and '0000:41:00.1' in c
assert re.search(r'\|9/9\s*\|RAID0\s*\|Optl',s)
assert re.search(r'Number of Drives per Span\s*=\s*1\b',s)
assert re.search(r'\|65:13\s*\|16\s*\|Online',s)
assert re.search(r'SN\s*=\s*69HV9T8F\b',p)
assert re.search(r'Media Error Count\s*=\s*0\b',p)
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
print('RESOLVED_TARGET: delete /c1/v9 single-disk RAID0 -> set /c1/e65/s13 SN=69HV9T8F GHS; OS and bootdrive 65:15 excluded')
PY
set -x
date -Is
ps3cli /c1 /v9 del
ps3cli /c1 /e65 /s13 add hotsparedrive
ps3cli /c1 /e65 /s13 show all | tee ghs/s13_after.txt
ps3cli /c1 /vall show | tee ghs/vds_after.txt
ps3cli /c1 /e65 /sall show | tee ghs/pds_after.txt
ps3cli /c1 show bootdrive
ipmitool sel elist > ghs/sel_after_set.txt
ps3cli /c1 show events type=latest count=30 > ghs/events_after_set.txt
grep -E '\|65:13[[:space:]]*\|16[[:space:]]*\|GHS' ghs/s13_after.txt
date -Is
