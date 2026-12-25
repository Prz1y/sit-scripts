#!/usr/bin/env bash
# Post-deployment verification snapshot for HygonMemCert-V0.1.7.
# Usage: verify-hygonmemcert.sh <ip>     (read-only)
set -u
export LC_ALL=C
D=/root/HygonMemCert-V0.1.7
echo "host=$(hostname) ip=$1 date=$(date -Is)"
echo "binary=$(stat -c '%A %s' "$D/HygonMemCert")"
echo "rdmsr=$(command -v rdmsr || echo MISSING)"
echo "msr_dev=$(ls /dev/cpu/0/msr 2>/dev/null || echo missing)"
echo "timezone=$(timedatectl show -p Timezone --value) ntp=$(timedatectl show -p NTPSynchronized --value)"
echo "--- hconfig.ini ---"
cat "$D/hconfig.ini"
echo "history=$(ls "$D/history" 2>/dev/null | tr '\n' ' ')"
echo "dmidecode_txt=$(stat -c %s /root/dmidecode.txt)B"
echo "dimm_count=$(dmidecode -t 17 | grep -c 'CXMR4E832R8AS-CB1C')"
exit 0
