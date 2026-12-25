#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
mkdir -p os_io/workload
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /v0 show all > os_io/baseline/v0_launch_gate.txt
ps3cli /c1 /e65 /s4 show all > os_io/baseline/replacement_s4.txt
python3 - <<'PY'
from pathlib import Path
import re,json,subprocess
v=Path('os_io/baseline/v0_launch_gate.txt').read_text();s=Path('os_io/baseline/replacement_s4.txt').read_text()
assert '22a5000155f71d1a' in v
assert re.search(r'\|0/0\s*\|RAID1\s*\|Optl',v)
assert re.search(r'\|65:13\s*\|21\s*\|Online',v)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert re.search(r'\|65:4\s*\|16\s*\|UBad\s*\|-',s)
assert re.search(r'SN\s*=\s*69HV9T8F',s)
assert re.search(r'Media Error Count\s*=\s*0\b',s)
dev=re.search(r'OS Drive Name\s*=\s*(/dev/\S+)',v).group(1)
assert dev=='/dev/sdc'
def check(n):
 assert not n.get('mountpoint'),n
 assert not list((Path('/sys/class/block')/Path(n['name']).name/'holders').glob('*')),n
 for child in n.get('children',[]):check(child)
for n in json.loads(subprocess.check_output(['lsblk','-J','-p','-o','NAME,MOUNTPOINT',dev]))['blockdevices']:check(n)
for name in ['fio','dd','badblocks','stress-ng']:assert subprocess.run(['pgrep','-x',name],stdout=subprocess.DEVNULL).returncode==1,name
print('RESOLVED: fio target /c1/v0 NAA22a5000155f71d1a /dev/sdc 32GB; OS excluded; replacement 65:4 SN69HV9T8F unconfigured')
PY
ps3cli /c1 /e65 /s4 set good
ps3cli /c1 /e65 /s4 show all | tee os_io/baseline/replacement_ready.txt
grep -E '\|65:4[[:space:]]*\|16[[:space:]]*\|UGood' os_io/baseline/replacement_ready.txt
cat /sys/block/sdc/stat > os_io/baseline/block_stat_before.txt
date -Is
