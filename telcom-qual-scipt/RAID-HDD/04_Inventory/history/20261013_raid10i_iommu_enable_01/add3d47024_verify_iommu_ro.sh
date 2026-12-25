#!/bin/bash
set -euo pipefail
export LC_ALL=C
printf '[Time]\n'
date --iso-8601=seconds
printf '[Identity]\n'
dmidecode -s system-serial-number
printf '[Boot ID]\n'
boot_id=$(cat /proc/sys/kernel/random/boot_id)
printf '%s\n' "$boot_id"
[ "$boot_id" != 33f1ad0c-33d3-471b-99be-cf001467fc31 ]
printf '[Boot time]\n'
uptime -s
printf '[OS]\n'
cat /etc/os-release
uname -r
printf '[Command line]\n'
cmdline=$(cat /proc/cmdline)
printf '%s\n' "$cmdline"
case " $cmdline " in *' iommu=pt '*) ;; *) exit 21;; esac
case " $cmdline " in *' amd_iommu=on '*) ;; *) exit 22;; esac
printf '[IOMMU initialization]\n'
journalctl -b -k --no-pager -o cat | grep -E 'iommu: Default domain type:|AMD-Vi: Interrupt remapping enabled|AMD-Vi: Lazy IO/TLB flushing enabled'
printf '[Network]\n'
ip -4 -brief address
printf 'IOMMU_CASE_PASS\n'
