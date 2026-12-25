#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_remaining_20261014
exec > >(tee "$base/restoration_terminal_raw.txt") 2>&1
run() { local label=$1;shift;printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n';ps3cli "$@" | tee "$base/work/$label.txt";grep -Eq 'Status *= *Success' "$base/work/$label.txt"; }
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]';then exit 4;fi
ps3cli /c1 /e65 /s7 abort rebuild help
run abort_auto_rebuild /c1 /e65 /s7 abort rebuild
run delete_changed_r5 /c1 /v2 del force
# Reserve VD1 so the restored RAID5 retains VD2. The fixture contains no mounted data.
run reserve_vd1 /c1 add vd r0 drives=65:7 size=1GB name=RESERVE_ID pdcache=off WT nora strip=64 SectorSize=512
run restore_r5 /c1 add vd r5 drives=65:8-11 size=67053GB name=RAID5 pdcache=off WT nora strip=64 SectorSize=512
run restore_r5_autobgi /c1 /v2 set autobgi=on
run delete_reserved_vd1 /c1 /v1 del force
run restored_vds /c1 /vall show
run restored_pds /c1 /e65 /sall show
ps3cli /c1 set help > "$base/work/controller_set_help.txt"