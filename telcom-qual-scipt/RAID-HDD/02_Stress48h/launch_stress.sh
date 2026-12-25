#!/usr/bin/env bash
# 48h 压力测试启动：基线 → 门禁 → 派发 worker 与监控两个 tmux 会话。不跑 fio 本身。
set -euo pipefail
cd /root/hdd_stress_20261022
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio || pgrep -f '[h]dd_fio_test.sh'; then echo STOP_ACTIVE_TEST; exit 20; fi
for s in hdd_stress_20261022 stress_watch; do
  if tmux has-session -t "$s" 2>/dev/null; then echo "STOP_TMUX_EXISTS $s"; exit 21; fi
done
for tool in fio tmux python3 ps3cli lspci; do command -v "$tool"; done
python3 -c 'import openpyxl; print(openpyxl.__version__)'
fio --version
getconf _NPROCESSORS_ONLN
free -h
df -h .

python3 - <<'PY'
"""48h 压力轮门禁：4 个 VD（RAID0/1/5/10）Optl、目标设备未挂载、PD 写缓存 Off。"""
import json
import re
from pathlib import Path

v = Path('baseline/vd_after.txt').read_text()
p = Path('baseline/pd_after.txt').read_text()
assert re.findall(r'Write Cache\s*=\s*(\w+)', p) == ['Off'] * 12, re.findall(r'Write Cache\s*=\s*(\w+)', p)
secs = re.split(r'^\s*/c1/v(\d+):\s*$', v, flags=re.M)
assert (len(secs) - 1) // 2 == 4, (len(secs) - 1) // 2
levels = {}
nodes = set()
for i in range(1, len(secs), 2):
    body = secs[i + 1]
    m = re.search(r'^\s*\|\d+/\d+\s*\|(RAID0|RAID1|RAID5|RAID10)\s*\|Optl\s*\|', body, re.M)
    assert m, secs[i]
    members = re.findall(r'^\s*\|65:(\d+)\s*\|\d+\s*\|\s*Online\s*\|', body, re.M)
    levels[m.group(1)] = len(members)
    nodes.add(re.search(r'OS Drive Name\s*= (/dev/\S+)', body).group(1))
    assert re.search(r'Active Operations\s*= None', body), secs[i]
assert levels == {'RAID0': 2, 'RAID1': 2, 'RAID5': 4, 'RAID10': 4}, levels
assert nodes == {'/dev/sdb', '/dev/sdc', '/dev/sdd', '/dev/sde'}, sorted(nodes)
blocks = json.loads(Path('baseline/lsblk_after.json').read_text())['blockdevices']


def busy(block):
    return any(block.get('mountpoints') or []) or any(busy(c) for c in block.get('children') or [])


for block in blocks:
    if '/dev/' + block['name'] in nodes:
        assert not busy(block), block
        assert not list(Path('/sys/class/block', block['name'], 'holders').iterdir()), block
print('GATE_PASS: RAID0/1/5/10 四个 VD Optl，12 盘 WCE Off，目标设备未挂载')
PY

lspci -t > baseline/pci_tree.txt
lspci -vv -s 41:00.1 > baseline/pci_controller.txt
dmesg -T > baseline/dmesg_launch.txt 2>/dev/null || true
for d in sdb sdc sdd sde; do
  smartctl -a "/dev/$d" > "baseline/smart_before_$d.txt" 2>&1 || echo "SMART_FAIL $d" >> baseline/smart_before_errors.txt
done
sha256sum *.sh *.conf > SHA256SUMS.txt
tmux new-session -d -s hdd_stress_20261022 'cd /root/hdd_stress_20261022 && bash worker_stress.sh > worker.log 2>&1'
tmux new-session -d -s stress_watch 'cd /root/hdd_stress_20261022 && bash watch_stress.sh > monitor.log 2>&1'
echo DISPATCHED=hdd_stress_20261022
