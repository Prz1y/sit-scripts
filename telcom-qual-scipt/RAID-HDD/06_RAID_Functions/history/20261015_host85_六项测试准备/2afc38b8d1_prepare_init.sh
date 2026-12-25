#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_sixcases_20261015
mkdir -p "$base/baseline" "$base/18_init"
exec > >(tee "$base/18_init/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@" 2>&1 | tee "$base/18_init/$label.txt"; local rc=${PIPESTATUS[0]}; set -e; printf 'EXIT_CODE=%s\n' "$rc"; [[ $rc == 0 ]] || return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
if pgrep -x 'fio|badblocks|stressapptest|memtester' >/dev/null; then echo STOP_ACTIVE_TEST; exit 42; fi
for pid in $(pgrep -x python3 || true); do printf 'PYTHON_PROCESS=%s SCRIPT=' "$pid"; tr '\0' '\n' < /proc/"$pid"/cmdline | awk 'NR==2 {print}'; done
ps3cli /c1 show all > "$base/baseline/controller.txt"
grep -q 'Product Name *= *3260-10i 4G' "$base/baseline/controller.txt"
grep -q 'PCI Address *= *0000:41:00.1' "$base/baseline/controller.txt"
ps3cli /c1 /vall show all > "$base/baseline/vds.txt"
ps3cli /c1 /eall /sall show all > "$base/baseline/pds.txt"
ps3cli /c3 /vall show all > "$base/baseline/excluded_18i_vds.txt"
ps3cli /c1 show events > "$base/baseline/events.txt"
grep -Eq '\|0:0 +\|23 +\|UGood' "$base/baseline/pds.txt"
grep -Eq '\|0:1 +\|24 +\|UGood' "$base/baseline/pds.txt"
grep -q 'SN *= *PPH9YBXP' "$base/baseline/pds.txt"
grep -q 'SN *= *PPHA8U6P' "$base/baseline/pds.txt"
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]'; then echo STOP_MOUNTED_TEST_DISK; exit 43; fi
run create_raid1 ps3cli /c1 add vd r1 drives=0:0-1 size=1GB name=CASE15_18_R1 pdcache=off WT nora strip=64 SectorSize=512
run fixture_vd ps3cli /c1 /v0 show all
grep -q 'CASE15_18_R1' "$base/18_init/fixture_vd.txt"
run disable_autobgi ps3cli /c1 /v0 set autobgi=off
run start_init ps3cli /c1 /v0 start init
grep -Eq 'Status *= *Success' "$base/18_init/start_init.txt"
run init_progress ps3cli /c1 /v0 show init
sleep 3
run init_final ps3cli /c1 /v0 show init
run init_events ps3cli /c1 show events
run final_vd ps3cli /c1 /v0 show all
printf '\nINIT_CAPTURE_COMPLETE\n'
