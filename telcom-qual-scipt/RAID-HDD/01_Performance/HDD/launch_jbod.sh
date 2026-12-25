#!/usr/bin/env bash
# 满盘直通（JBOD）轮启动：基线快照 → 门禁 → tmux 派发 worker。不跑 fio 本身。
set -euo pipefail
cd /root/hdd_jbod_20261022
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio || pgrep -f '[h]dd_fio_test.sh'; then echo STOP_ACTIVE_TEST; exit 20; fi
if tmux has-session -t hdd_jbod_20261022 2>/dev/null; then echo STOP_TMUX_EXISTS; exit 21; fi
for tool in fio tmux python3 ps3cli lspci; do command -v "$tool"; done
python3 -c 'import openpyxl; print(openpyxl.__version__)'
fio --version
getconf _NPROCESSORS_ONLN
free -h
df -h .

python3 - <<'PY'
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
PY

lspci -t > baseline/pci_tree.txt
lspci -vv -s 41:00.1 > baseline/pci_controller.txt
dmesg -T > baseline/dmesg_launch.txt 2>/dev/null || true
sha256sum *.sh *.conf > SHA256SUMS.txt
tmux new-session -d -s hdd_jbod_20261022 'cd /root/hdd_jbod_20261022 && bash worker_jbod.sh > worker.log 2>&1'
echo DISPATCHED=hdd_jbod_20261022
