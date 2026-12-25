#!/usr/bin/env bash
set -euo pipefail
cd /root/hdd_12raid0_20261015
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio || pgrep -f '[h]dd_fio_test.sh'; then echo STOP_ACTIVE_TEST; exit 20; fi
for tool in fio tmux python3 ps3cli lspci; do command -v "$tool"; done
python3 -c 'import openpyxl; print(openpyxl.__version__)'
fio --version
getconf _NPROCESSORS_ONLN
free -h
df -h .
ps3cli /c1 show > baseline/controller_before.txt
grep -q 'P02010060AS14347' baseline/controller_before.txt
grep -q '0000:41:00.1' baseline/controller_before.txt
ps3cli /c1 /vall show all > baseline/vd_before.txt
ps3cli /c1 /e65 /sall show all > baseline/pd_before.txt
lsblk -J -o NAME,TYPE,SIZE,MOUNTPOINTS > baseline/lsblk.json
python3 gate.py
lspci -t > baseline/pci_tree.txt
lspci -vv -s 41:00.1 > baseline/pci_controller.txt
for f in /sys/bus/pci/devices/0000:41:00.1/current_link_speed /sys/bus/pci/devices/0000:41:00.1/current_link_width; do printf '%s=' "$f"; cat "$f"; done > baseline/pcie_link.txt
dmesg -T > baseline/dmesg_before.txt
if command -v ipmitool >/dev/null 2>&1; then ipmitool sel elist > baseline/sel_before.txt 2>&1 || true; fi
sha256sum *.sh *.conf *.py > SHA256SUMS.txt
tmux new-session -d -s hdd_12raid0_20261015 'cd /root/hdd_12raid0_20261015 && bash worker.sh > worker.log 2>&1'
echo DISPATCHED=hdd_12raid0_20261015
