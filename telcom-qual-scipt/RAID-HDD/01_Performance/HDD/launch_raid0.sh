#!/usr/bin/env bash
# 满盘单盘 RAID0 轮启动：门禁 → tmux 派发 worker。不跑 fio 本身。
set -euo pipefail
cd /root/hdd_raid0_20261022
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio || pgrep -f '[h]dd_fio_test.sh'; then echo STOP_ACTIVE_TEST; exit 20; fi
if tmux has-session -t hdd_raid0_20261022 2>/dev/null; then echo STOP_TMUX_EXISTS; exit 21; fi
for tool in fio tmux python3 ps3cli lspci; do command -v "$tool"; done
python3 -c 'import openpyxl; print(openpyxl.__version__)'
fio --version
getconf _NPROCESSORS_ONLN
free -h
df -h .

python3 - <<'PY'
"""单盘 RAID0 轮门禁：12 个一驱 RAID0 VD、Optl、无活动操作、目标盘未挂载、PD 写缓存 Off。"""
import json
import re
import subprocess
from pathlib import Path

v = Path('baseline/vd_after.txt').read_text()
p = Path('baseline/pd_after.txt').read_text()
assert re.findall(r'Write Cache\s*=\s*(\w+)', p) == ['Off'] * 12, re.findall(r'Write Cache\s*=\s*(\w+)', p)
sections = re.split(r'^\s*/c1/v(\d+):\s*$', v, flags=re.M)
assert len(sections) == 25, len(sections)
nodes = set()
slots = set()
for i in range(1, len(sections), 2):
    vd, body = sections[i:i + 2]
    assert re.search(r'^\s*\|\d+/\d+\s*\|RAID0\s*\|Optl\s*\|', body, re.M), vd
    assert re.search(r'Active Operations\s*= None', body), vd
    assert re.search(r'Number of Drives per Span\s*= 1\b', body), vd
    members = re.findall(r'^\s*\|65:(\d+)\s*\|\d+\s*\|Online\s*\|', body, re.M)
    assert len(members) == 1, (vd, members)
    slots.add(int(members[0]))
    nodes.add(re.search(r'OS Drive Name\s*= (/dev/\S+)', body).group(1))
expected = {'/dev/sd' + chr(c) for c in range(ord('b'), ord('m') + 1)}
assert nodes == expected, sorted(nodes)
assert slots == set(range(4, 16)), sorted(slots)
blocks = json.loads(Path('baseline/lsblk_after.json').read_text())['blockdevices']


def busy(block):
    return any(block.get('mountpoints') or []) or any(busy(c) for c in block.get('children') or [])


for block in blocks:
    if '/dev/' + block['name'] in expected:
        assert not busy(block), block
        assert not list(Path('/sys/class/block', block['name'], 'holders').iterdir()), block
print('GATE_PASS: 12 single-disk RAID0 VDs, WCE Off, no active VD operations, unmounted targets')
PY

lspci -t > baseline/pci_tree.txt
lspci -vv -s 41:00.1 > baseline/pci_controller.txt
dmesg -T > baseline/dmesg_launch.txt 2>/dev/null || true
sha256sum *.sh *.conf > SHA256SUMS.txt
tmux new-session -d -s hdd_raid0_20261022 'cd /root/hdd_raid0_20261022 && bash worker_raid0.sh > worker.log 2>&1'
echo DISPATCHED=hdd_raid0_20261022
