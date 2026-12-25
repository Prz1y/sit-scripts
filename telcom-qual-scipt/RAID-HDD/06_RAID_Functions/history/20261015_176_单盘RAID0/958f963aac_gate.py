import json
import re
from pathlib import Path

v = Path('baseline/vd_before.txt').read_text()
p = Path('baseline/pd_before.txt').read_text()
assert re.findall(r'Write Cache\s*=\s*(\w+)', p) == ['Off'] * 12
sections = re.split(r'^\s*/c1/v(\d+):\s*$', v, flags=re.M)
assert len(sections) == 25
nodes = set()
slots = set()
for i in range(1, len(sections), 2):
    vd, body = sections[i:i+2]
    assert re.search(r'^\s*\|\d+/\d+\s*\|RAID0\s*\|Optl\s*\|', body, re.M), vd
    assert re.search(r'Active Operations\s*= None', body), vd
    members = re.findall(r'^\s*\|65:(\d+)\s*\|\d+\s*\|Online\s*\|', body, re.M)
    assert len(members) == 1, vd
    slots.add(int(members[0]))
    nodes.add(re.search(r'OS Drive Name\s*= (\S+)', body).group(1))
expected = {'/dev/sd' + chr(c) for c in range(ord('b'), ord('m')+1)}
assert nodes == expected
assert slots == set(range(4, 16))
blocks = json.loads(Path('baseline/lsblk.json').read_text())['blockdevices']
def busy(block):
    return any(block.get('mountpoints') or []) or any(busy(c) for c in block.get('children', []))
for block in blocks:
    if '/dev/' + block['name'] in expected:
        assert not busy(block), block
        assert not list(Path('/sys/class/block', block['name'], 'holders').iterdir()), block
print('GATE_PASS: 12 one-disk RAID0 VDs, WCE Off, no active VD operations or mounted/held targets')
