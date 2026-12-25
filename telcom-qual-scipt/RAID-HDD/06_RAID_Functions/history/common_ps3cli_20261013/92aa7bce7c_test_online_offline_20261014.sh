#!/bin/bash
set -u
export LC_ALL=C
base=/root/ps3cli_remaining_20261014
exec > >(tee "$base/online_offline_terminal_raw.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]] || exit 3
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]';then exit 4;fi
ps3cli /c1 /e65 /s11 show all > "$base/work/online_before.txt"
grep -Eq '\|65:11 *\|22 *\|Online *\|2 *\|' "$base/work/online_before.txt" || exit 5
ps3cli /c1 /vall show bgi > "$base/work/bgi_before_offline.txt"
ps3cli /c1 /vall show cc > "$base/work/cc_before_offline.txt"
if grep -E '\|[0-9]+ *\|[0-9]+ *\|In Progress' "$base/work/bgi_before_offline.txt" "$base/work/cc_before_offline.txt";then exit 6;fi
printf '\n[%s] OFFLINE_COMMAND\n' "$(date -Is)"
ps3cli /c1 /e65 /s11 set offline | tee "$base/work/set_offline.txt"
echo "${PIPESTATUS[0]}" > "$base/work/set_offline.exit"
ps3cli /c1 /e65 /s11 show all | tee "$base/work/offline_readback.txt"
ps3cli /c1 /v2 show | tee "$base/work/vd_offline.txt"
printf '\n[%s] ONLINE_COMMAND\n' "$(date -Is)"
ps3cli /c1 /e65 /s11 set online force | tee "$base/work/set_online.txt"
echo "${PIPESTATUS[0]}" > "$base/work/set_online.exit"
ps3cli /c1 /e65 /s11 show all | tee "$base/work/online_readback.txt"
ps3cli /c1 /v2 show | tee "$base/work/vd_online.txt"
ipmitool sel elist > "$base/work/sel_after_online_offline.txt"
printf '\nVD_EXCLUDE_PATROL_HELP\n';ps3cli /c1 /v0 set help