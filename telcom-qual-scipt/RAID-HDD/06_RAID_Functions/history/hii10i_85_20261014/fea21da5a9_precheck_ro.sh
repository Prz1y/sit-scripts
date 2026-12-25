#!/bin/bash
set -u
printf 'OBSERVED_AT='; date --iso-8601=seconds
printf 'SYSTEM_SERIAL='; dmidecode -s system-serial-number
printf '\nCONTROLLER_TOOL\n'; command -v ps3cli || true
printf '\nCONTROLLERS\n'; ps3cli show
for controller in 0 1; do
 printf '\nCONTROLLER_%s\n' "$controller"
 ps3cli "/c$controller" show all
 done
printf '\nBLOCK_DEVICES\n'; lsblk -o NAME,TYPE,SIZE,MODEL,SERIAL,MOUNTPOINTS
printf '\nBMC_NETWORK\n'; ipmitool lan print 1