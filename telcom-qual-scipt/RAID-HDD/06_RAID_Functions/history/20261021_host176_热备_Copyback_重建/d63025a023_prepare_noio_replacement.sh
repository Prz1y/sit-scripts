#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_noio_retry/replacement
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /v6 show all > os_noio_retry/replacement/v6_before.txt
ps3cli /c1 /e65 /s10 show all > os_noio_retry/replacement/replacement_before.txt
ps3cli /c1 /v0 show all > os_noio_retry/replacement/v0_gate.txt
python3 - <<'PY'
import pathlib,re,subprocess,json
s=pathlib.Path('os_noio_retry/replacement/v6_before.txt').read_text();p=pathlib.Path('os_noio_retry/replacement/replacement_before.txt').read_text();v=pathlib.Path('os_noio_retry/replacement/v0_gate.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Dgrd',v)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert re.search(r'\|6/6\s*\|RAID0\s*\|Optl',s)
assert re.search(r'Number of Drives per Span\s*=\s*1\b',s)
assert re.search(r'\|65:10\s*\|21\s*\|Online',s)
assert re.search(r'SN\s*=\s*66JP8LNL\b',p)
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
print('RESOLVED_TARGET: delete /c1/v6 single-disk RAID0 to release 65:10 SN=66JP8LNL as replacement; VD0/OS/65:15 excluded')
PY
set -x
date -Is
ps3cli /c1 /v6 del
ps3cli /c1 /e65 /s10 show all | tee os_noio_retry/replacement/replacement_ready.txt
grep -E '\|65:10[[:space:]]*\|21[[:space:]]*\|UGood' os_noio_retry/replacement/replacement_ready.txt
ps3cli /c1 /e65 /s10 start locate
ps3cli /c1 /vall show > os_noio_retry/replacement/vds_ready.txt
ipmitool sel elist > os_noio_retry/replacement/sel_ready.txt
date -Is
echo NOIO_REPLACEMENT_65_10_SN_66JP8LNL_LOCATE_ON
