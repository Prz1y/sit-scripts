#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item10_os_85_20261014
mkdir -p "$base/baseline" "$base/smoke_member_slot0"
out="$base/smoke_member_slot0"
exec > >(tee "$out/terminal_raw.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
run(){ local label=$1;shift;printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n';local rc;set +e;timeout 45 ps3cli "$@" > "$out/$label.txt" 2>&1;rc=$?;set -e;cat "$out/$label.txt";echo "$rc" > "$out/$label.exit";[[ $rc == 0 ]] && grep -Eq '^ *Status *= *Success' "$out/$label.txt"; }
run controller /c1 show all
grep -q 'PCI Address *= *0000:41:00.1' "$out/controller.txt"
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]';then exit 4;fi
ps3cli /c1 /vall show all > "$base/baseline/vds.txt"
ps3cli /c1 /e0 /sall show all > "$base/baseline/pds.txt"
ps3cli /c3 /vall show all > "$base/baseline/18i_vds.txt"
ps3cli /c1 /vall show autobgi > "$base/baseline/autobgi.txt"
ipmitool sel elist > "$base/baseline/sel.txt"
grep -q 'RAID5' "$base/baseline/vds.txt";grep -q 'RAID10' "$base/baseline/vds.txt"
run delete_r5 /c1 /v0 del force
run delete_r10 /c1 /v1 del force
run create_member_fixture /c1 add vd r1 drives=0:0-1 size=16GB name=ITEM10_MEMBER pdcache=off WT nora strip=64 SectorSize=512
run autobgi_off /c1 /v0 set autobgi=off
run init /c1 /v0 start init
sleep 5
run init_readback /c1 /v0 show init
grep -q 'Not in Progress' "$out/init_readback.txt"
run add_hotspare /c1 /e0 /s2 add hotsparedrive
run spare_before /c1 /e0 /s2 show all
grep -Eq '\|0:2 *\|[0-9]+ *\|GHS *\|' "$out/spare_before.txt"
run reserve_other_disks /c1 add vd r0 drives=0:3-7 size=1GB name=ITEM10_RESERVED pdcache=off WT nora strip=64 SectorSize=512
run capture_rate /c1 set rebuildrate=5
run before_pd /c1 /e0 /s0 show all
run before_vd /c1 /v0 show all
ipmitool sel elist > "$out/sel_before.txt"
run offline /c1 /e0 /s0 set offline || true
run offline_pd /c1 /e0 /s0 show all || true
run offline_vd /c1 /v0 show all || true
sleep 3
run replacement_pd /c1 /e0 /s2 show all || true
run replacement_progress /c1 /e0 /s2 show rebuild || true
run online_force /c1 /e0 /s0 set online force || true
run online_pd /c1 /e0 /s0 show all || true
run online_vd /c1 /v0 show all || true
seen_running=0;deadline=$((SECONDS+180));sample=0
mkdir -p "$out/rebuild_samples"
while (( SECONDS < deadline ));do
 sample=$((sample+1));file=$(printf '%s/rebuild_samples/%04d.txt' "$out" "$sample")
 { date -Is;ps3cli /c1 /v0 show;ps3cli /c1 /e0 /s2 show rebuild;ps3cli /c1 /e0 /s2 show; } > "$file" 2>&1
 if grep -q '|In Progress' "$file";then seen_running=1;[[ -f "$out/rebuild_running.txt" ]] || cp "$file" "$out/rebuild_running.txt";fi
 if grep -Eq '\|0/0 *\|RAID1 *\|Optl' "$file" && grep -Eq '\|0:2 *\|[0-9]+ *\|Online' "$file";then cp "$file" "$out/rebuild_completed.txt";break;fi
 sleep 1
done
ipmitool sel elist > "$out/sel_after.txt"
offline_state=0;online_state=0;completed=0
grep -Eq '\|0:0 *\|[0-9]+ *\|Offline' "$out/offline_pd.txt" && offline_state=1
grep -Eq '\|0:0 *\|[0-9]+ *\|Online' "$out/online_pd.txt" && online_state=1
[[ -f "$out/rebuild_completed.txt" ]] && completed=1
printf 'OFFLINE_NATIVE_STATE=%s;ONLINE_NATIVE_STATE=%s;SPARE_RUNNING=%s;SPARE_COMPLETED=%s\n' "$offline_state" "$online_state" "$seen_running" "$completed" > "$out/result.txt"
cat "$out/result.txt"
echo COMMAND_SMOKE_COMPLETE_REVIEW_BEFORE_MATRIX > "$base/STATUS.txt"
echo 0 > "$base/smoke_exit.txt"