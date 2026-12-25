"""直通（JBOD）轮前置门禁：12 盘 JBOD、0 VD、12 个数据盘未挂载/无 holder、写缓存 Off。"""
import json
import re
import subprocess
from pathlib import Path

pd = Path('baseline/pd_after.txt').read_text()
rows = re.findall(r'^\s*\|\s*65:(\d+)\s*\|\s*\d+\s*\|\s*(\w+)\s*\|', pd, re.M)
states = {}
for slot, st in rows:
    states.setdefault(int(slot), st)
assert sorted(states) == list(range(4, 16)), sorted(states)
assert all(v == 'JBOD' for v in states.values()), states

vd = Path('baseline/vd_after.txt').read_text()
assert not re.search(r'\|\s*\d+/\d+\s*\|', vd), 'VD still present'

blocks = json.loads(Path('baseline/lsblk_after.json').read_text())['blockdevices']


def busy(block):
    return any(block.get('mountpoints') or []) or any(busy(c) for c in block.get('children') or [])


data = [b for b in blocks if b.get('type') == 'disk' and b.get('size') == '21.8T']
assert len(data) == 12, [b['name'] for b in data]
nodes = {'/dev/' + b['name'] for b in data}
assert nodes == {'/dev/sd' + chr(c) for c in range(ord('b'), ord('m') + 1)}, sorted(nodes)
for b in data:
    assert not busy(b), b
    assert not list(Path('/sys/class/block', b['name'], 'holders').iterdir()), b

for node in sorted(nodes):
    out = subprocess.run(['hdparm', '-W', node], capture_output=True, text=True).stdout
    line = [x for x in out.splitlines() if 'write' in x.lower()]
    assert line and re.search(r'[=:]\s*0\b', line[0]), (node, line)

print('GATE_PASS: 12 JBOD PDs, 0 VD, 12 unmounted/held data disks, WCE Off')
