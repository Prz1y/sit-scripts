#!/bin/bash
# Precheck before RAID driver install on 10.8.149.176
echo "=== OS ==="
head -3 /etc/os-release 2>/dev/null
uname -r
echo "=== PCI storage/raid ==="
lspci -nn | grep -iE "raid|sas|sata|storage"
echo "=== Loaded storage modules ==="
lsmod | grep -iE "megaraid|mpt3sas|aacraid|smartpqi|hpsa|arcmsr|3snic|sata|sas" | head -10
echo "=== Driver versions ==="
for m in megaraid_sas mpt3sas 3snic smartpqi aacraid hpsa; do
  v=$(modinfo -F version "$m" 2>/dev/null)
  [ -n "$v" ] && echo "$m: $v"
done
echo "=== Installed raid-related packages ==="
rpm -qa 2>/dev/null | grep -iE "raid|mpt|megaraid|3snic|sas" | head -10
dpkg -l 2>/dev/null | grep -iE "raid|mpt|megaraid|3snic|sas" | head -10
echo "=== Vendor CLI tools ==="
command -v storcli64 storcli arcconf ssacli 2>/dev/null
echo "=== Driver-like files in /root /tmp /home ==="
find /root /tmp /home -maxdepth 3 \( -name "*.rpm" -o -name "*.deb" -o -name "*.ko" -o -name "*driver*" -o -name "*.tar.gz" -o -name "*.zip" \) -mmin -100000 2>/dev/null | head -20
echo "=== done ==="
