#!/bin/bash
# Read-only probe for OFED + FW flash + ps3stor prep. No changes.
echo "=== HOST ==="
hostname; hostname -I 2>/dev/null
echo "=== OS ==="
grep -E "^(NAME|VERSION)=" /etc/os-release
echo "=== KERNEL/ARCH ==="
uname -r; uname -m
echo "=== CPU ==="
lscpu | grep -E "Model name|^CPU\(s\)|Socket"
echo "=== MEM ==="
free -g | sed -n '2p'
echo "=== BLOCK ==="
lsblk -d -o NAME,SIZE,MODEL,TRAN 2>/dev/null
echo "=== SPACE ==="
df -h / /tmp /var 2>/dev/null | sed -n '1,4p'
echo "=== NETPCIE ==="
lspci -nn | grep -iE "15b3|ethernet|network"
echo "=== RAIDPCIE ==="
lspci -nn | grep -i "1ff2:" || echo "no 1ff2 device"
echo "=== IFACES ==="
for i in $(ls /sys/class/net); do
  if [ -e "/sys/class/net/$i/device" ]; then
    drv=$(ethtool -i "$i" 2>/dev/null)
    echo "$i | $(echo "$drv" | grep -E '^(driver|version):' | tr '\n' ' ') | fw:$(echo "$drv" | grep '^firmware-version:' | cut -d: -f2-)"
  else
    echo "$i | virtual"
  fi
done
echo "=== OFED ==="
if command -v ofed_info >/dev/null 2>&1; then ofed_info -s; else echo "ofed_info: not installed"; fi
rpm -qa 2>/dev/null | grep -iE "mlnx|ofed|mft|doca" | head -20
lsmod | grep -E "^mlx5" | head -3
echo "=== MFT ==="
command -v flint mst mlxfwmanager mlxconfig 2>/dev/null || echo "mft tools: none"
echo "=== PS3 ==="
lspci -d 1ff2: 2>/dev/null || true
lsmod | grep ps3 || echo "ps3 module: not loaded"
command -v ps3cli || echo "ps3cli: not installed"
rpm -qa 2>/dev/null | grep -i ps3
echo "=== BUILDENV ==="
ls /usr/src/kernels/ 2>/dev/null || echo "no /usr/src/kernels"
gcc --version 2>/dev/null | head -1 || echo "no gcc"
make --version 2>/dev/null | head -1 || echo "no make"
rpm -qa | grep -iE "kernel-devel|kernel-headers"
echo "=== YUMREPO ==="
yum repolist 2>/dev/null | head -8 || echo "yum repolist failed"
echo "=== TOOLS ==="
for c in ibstat ibv_devinfo ethtool lsscsi unzip md5sum tmux perl tc sshpass; do command -v $c >/dev/null 2>&1 && echo "$c: yes" || echo "$c: NO"; done
echo "=== PROBE DONE ==="
