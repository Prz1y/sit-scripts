#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_noio/baseline
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /v0 show all > os_noio/baseline/v0.txt
ps3cli /c1 /e65 /s4 show all > os_noio/baseline/target_s4.txt
ps3cli /c1 /e65 /s13 show all > os_noio/baseline/replacement_s13.txt
python3 - <<'PY'
from pathlib import Path
import re,subprocess,json
v=Path('os_noio/baseline/v0.txt').read_text();t=Path('os_noio/baseline/target_s4.txt').read_text();s=Path('os_noio/baseline/replacement_s13.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Optl',v)
assert re.search(r'\|65:4\s*\|15\s*\|Online',v)
assert re.search(r'SN\s*=\s*66J94GML',t)
assert re.search(r'\|65:13\s*\|16\s*\|GHS',s)
assert re.search(r'SN\s*=\s*69HV9T8F',s)
dev=re.search(r'OS Drive Name\s*=\s*(/dev/\S+)',v).group(1)
assert dev!='/dev/sda'
def check(n):
 assert not n.get('mountpoint'),n
 assert not list((Path('/sys/class/block')/Path(n['name']).name/'holders').glob('*')),n
 for child in n.get('children',[]):check(child)
for n in json.loads(subprocess.check_output(['lsblk','-J','-p','-o','NAME,MOUNTPOINT',dev]))['blockdevices']:check(n)
for name in ['fio','dd','badblocks','stress-ng']:assert subprocess.run(['pgrep','-x',name],stdout=subprocess.DEVNULL).returncode==1,name
print('RESOLVED: VD0 RAID1 Optimal; member 65:4 SN=66J94GML; replacement 65:13 SN=69HV9T8F; no IO or mounts')
PY
date -Is
ps3cli /c1 /e65 /s13 delete hotsparedrive
ps3cli /c1 /e65 /s13 show | tee os_noio/baseline/replacement_ready.txt
grep -E '\|65:13[[:space:]]*\|16[[:space:]]*\|UGood' os_noio/baseline/replacement_ready.txt
ps3cli /c1 /e65 /sall show > os_noio/baseline/pds_ready.txt
ps3cli /c1 /e65 /s4 show moveback > os_noio/baseline/moveback.txt
ipmitool sel elist > os_noio/baseline/sel.txt
ps3cli /c1 show events type=latest count=80 > os_noio/baseline/events.txt
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,SERIAL > os_noio/baseline/lsblk.txt
touch ghs/observe/stop_requested
date -Is
echo OS_NOIO_RAID1_READY_FOR_PULL_65_4_SN_66J94GML
