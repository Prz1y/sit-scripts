#!/bin/bash
set -u
base=/root/ps3cli_item09_os_85_20261014_round2
out="$base/cases/rebuild_physical_pull"
printf 'CURRENT_IDENTITY_AND_STATE\n'
ps3cli /c1 /e0 /s0 show all > "$out/reinsert_fault_pd.txt"
ps3cli /c1 /v1 show all > "$out/reinsert_fault_vd.txt"
ps3cli /c1 /e0 /s0 show rebuild > "$out/reinsert_fault_rebuild.txt"
ipmitool sel elist > "$out/reinsert_fault_sel.txt"
cat "$out/reinsert_fault_rebuild.txt"
grep -E 'SN *=|\|0:0|\|1/1|Active Operations' "$out/reinsert_fault_pd.txt" "$out/reinsert_fault_vd.txt"
ps3cli /c1 show events > "$out/reinsert_fault_events.txt"
cat "$out/STATUS.txt"
printf '\nREBUILD_CONTEXT\n';ps3cli /c1 show all | grep -E 'Auto Rebuild|RebuildRate|Rebuild Rate|Auto.*BGI'