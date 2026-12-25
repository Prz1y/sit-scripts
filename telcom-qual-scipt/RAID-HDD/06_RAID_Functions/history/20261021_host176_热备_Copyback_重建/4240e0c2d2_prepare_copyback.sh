#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p copyback
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /v8 show all > copyback/v8_before.txt
ps3cli /c1 /e65 /s12 show all > copyback/replacement_before.txt
ps3cli /c1 /v0 show all > copyback/v0_gate.txt
python3 - <<'PY'
import pathlib,re,subprocess,json
s=pathlib.Path('copyback/v8_before.txt').read_text();p=pathlib.Path('copyback/replacement_before.txt').read_text();v=pathlib.Path('copyback/v0_gate.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Optl',v)
assert re.search(r'\|65:13\s*\|16\s*\|Online',v)
assert re.search(r'\|8/8\s*\|RAID0\s*\|Optl',s)
assert re.search(r'Number of Drives per Span\s*=\s*1\b',s)
assert re.search(r'\|65:12\s*\|15\s*\|Online',s)
assert re.search(r'SN\s*=\s*66J94GML\b',p)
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
print('RESOLVED_TARGET: delete /c1/v8 single-disk RAID0 to release 65:12 SN=66J94GML as replacement; VD0/OS/65:15 excluded')
PY
set -x
date -Is
ps3cli /c1 /v8 del
ps3cli /c1 /e65 /s12 show all | tee copyback/replacement_ready.txt
grep -E '\|65:12[[:space:]]*\|15[[:space:]]*\|UGood' copyback/replacement_ready.txt
ps3cli /c1 /e65 /s12 start locate
ps3cli /c1 /vall show > copyback/vds_ready.txt
ipmitool sel elist > copyback/sel_ready.txt
date -Is
echo COPYBACK_REPLACEMENT_65_12_SN_66J94GML_LOCATE_ON
