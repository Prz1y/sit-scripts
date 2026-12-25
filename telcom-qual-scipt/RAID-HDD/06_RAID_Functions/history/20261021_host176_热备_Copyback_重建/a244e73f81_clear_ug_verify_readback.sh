#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /call show > clear_to_ug/final/controllers.txt
ps3cli /c1 /e65 /sall show > clear_to_ug/final/pds.txt
ps3cli /c1 /fall show > clear_to_ug/final/foreign.txt || true
ps3cli /c1 show bootdrive > clear_to_ug/final/bootdrive.txt
ps3cli /c1 show eghs > clear_to_ug/final/emergency.txt
ps3cli /c1 show moveback > clear_to_ug/final/moveback.txt
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL > clear_to_ug/final/lsblk.txt
python3 - <<'PY'
from pathlib import Path
import re,subprocess,json
base=Path('clear_to_ug/final');c=(base/'controllers.txt').read_text()
assert re.findall(r'Virtual Drives Count\s*=\s*(\d+)',c)==['0','0']
p=(base/'pds.txt').read_text();rows=re.findall(r'\|65:(\d+)\s*\|\d+\s*\|(\w+)\s*\|([^|]+)\|',p)
assert len(rows)==12 and set(int(x[0]) for x in rows)==set(range(4,16))
assert all(state=='UGood' and dg.strip()=='-' for slot,state,dg in rows),rows
f=(base/'foreign.txt').read_text()
assert 'Foreign configuration not found' in f or re.search(r'Total Foreign Drive Groups\s*=\s*0',f)
assert 'No Boot Drive' in (base/'bootdrive.txt').read_text()
s=json.loads(subprocess.check_output(['lsblk','-J','-d','-o','NAME,SERIAL','/dev/sda']))['blockdevices'][0]
assert s['serial']=='VDF25020800A002642'
assert subprocess.run(['pgrep','-x','fio'],stdout=subprocess.DEVNULL).returncode==1
print('PASS: c0 VD=0, c1 VD=0; all12 test disks UGood/no Foreign/no BootDrive; OS sda unchanged; no fio')
PY
findmnt /
cat clear_to_ug/final/bootdrive.txt
cat clear_to_ug/final/emergency.txt
cat clear_to_ug/final/moveback.txt
date -Is | tee clear_to_ug/final/time.txt
