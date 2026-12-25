#!/usr/bin/env bash
# Deploy the HygonMemCert AVL suite per the vendor guide (验证说明20261125.txt
# + 海光认证工具使用说明.pdf). Expects /root/HygonMemCert-V0.1.7.zip and
# /root/msr-tools_1.3-4ubuntu0.1_amd64.deb already uploaded.
# Installs msr-tools, unpacks the suite with full permissions, attempts the
# vendor `reset` (rebuilds the CPU-selected config, archives old log/result),
# sets the timezone to Asia/Shanghai, and captures dmidecode.txt for the
# license application. Read-only toward the rest of the system.
set -u
export LC_ALL=C
D=/root/HygonMemCert-V0.1.7
ZIP=/root/HygonMemCert-V0.1.7.zip
DEB=/root/msr-tools_1.3-4ubuntu0.1_amd64.deb

echo "== identity =="
echo "host=$(hostname) date=$(date -Is)"
echo "serial=$(cat /sys/class/dmi/id/product_serial) board=$(cat /sys/class/dmi/id/board_serial) product=$(cat /sys/class/dmi/id/product_name)"
grep -m1 'model name' /proc/cpuinfo || true

echo "== msr-tools =="
if dpkg -s msr-tools >/dev/null 2>&1; then
  echo "msr-tools already installed: $(dpkg -s msr-tools | grep -E '^Version:')"
else
  dpkg -i "$DEB" 2>&1 | tail -n 3
fi
echo "rdmsr=$(command -v rdmsr || echo MISSING)"
if lsmod | grep -q '^msr '; then echo "msr_module=loaded"; else modprobe msr && echo "msr_module=loaded_by_modprobe"; fi
ls -l /dev/cpu/0/msr || echo "WARN no /dev/cpu/0/msr"

echo "== unpack =="
[ -f "$ZIP" ] || { echo "ZIP_MISSING"; exit 1; }
if [ -d "$D" ]; then echo "DIR_EXISTS $D"; exit 1; fi
python3 -m zipfile -e "$ZIP" /root/
[ -d "$D" ] || { echo "UNPACK_FAILED"; exit 1; }
echo "unpacked_entries=$(find "$D" | wc -l)"
ls -l "$D/HygonMemCert" "$D/config.ini" "$D/hconfig.ini" "$D/d4config.ini"
chmod -R 777 "$D"
echo "perms=chmod -R 777 applied"

echo "== vendor reset attempt (rebuild CPU-selected config, archive old log/result) =="
cd "$D" || exit 1
timeout 90 ./HygonMemCert reset > /root/hmc_reset.log 2>&1
echo "reset_rc=$?"
tail -n 25 /root/hmc_reset.log

echo "== ini files after reset =="
for f in config.ini hconfig.ini d4config.ini; do
  echo "--- $f ---"
  cat "$D/$f" 2>/dev/null
done
echo "--- history ---"
ls -la "$D/history" 2>/dev/null || echo "no history dir"

echo "== timezone =="
timedatectl set-timezone Asia/Shanghai
timedatectl | head -n 6

echo "== dmidecode for license application =="
dmidecode > /root/dmidecode.txt
echo "dmidecode_txt_bytes=$(stat -c %s /root/dmidecode.txt)"
dmidecode -t 0 | grep -aE 'Vendor|Version|Release' | head -n 3
dmidecode -t 1 | grep -aE 'Manufacturer|Product Name|Serial' | head -n 4
dmidecode -t 4 | grep -aE 'Version|Manufacturer' | head -n 4
dmidecode -t 17 | grep -aE 'Type:|Speed:|Configured Memory Speed' | head -n 8
echo "dimm_count=$(dmidecode -t 17 | grep -c 'CXMR4E832R8AS-CB1C')"
echo "DEPLOY_DONE"
