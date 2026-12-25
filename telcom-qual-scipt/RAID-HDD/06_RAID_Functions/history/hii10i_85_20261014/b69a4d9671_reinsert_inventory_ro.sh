#!/bin/bash
set -u
out=/root/ps3cli_item09_os_85_20261014_round2/cases/rebuild_physical_pull
ps3cli /c1 /eall /sall show all > "$out/reinsert_all_pds.txt"
printf 'CURRENT_DISKS\n';ps3cli /c1 /eall /sall show
printf '\nTARGET_SERIAL_MATCH\n';awk '/Drive \/c1.* - Detailed Information:/{ctx=$0} /SN *= *PPH9YBXP/{print ctx;print}' "$out/reinsert_all_pds.txt"
printf '\nFOREIGN_CONFIG\n';ps3cli /c1 /fall show all > "$out/reinsert_foreign.txt";cat "$out/reinsert_foreign.txt"
printf '\nMONITOR_CURRENT\n';cat "$out/STATUS.txt"