#!/bin/bash
set -u
base=/root/ps3cli_item09_os_85_20261014_round2
out="$base/cases/rebuild_physical_pull"
printf 'OBSERVED_AT=';date -Is
printf '\nMONITOR_SESSION\n';tmux has-session -t item09_rebuild_85 2>&1
printf '\nMONITOR_STATE\n';cat "$out/STATUS.txt"
printf '\nPULL_EVIDENCE\n';if [[ -f "$out/pull_detected.txt" ]];then cat "$out/pull_detected.txt";else echo NO_CAPTURED_PULL_YET;fi
printf '\nCURRENT_VD\n';ps3cli /c1 /v1 show all > "$out/operator_pull_vd.txt";cat "$out/operator_pull_vd.txt"
printf '\nCURRENT_PDS\n';ps3cli /c1 /e0 /sall show > "$out/operator_pull_pds.txt";cat "$out/operator_pull_pds.txt"
ipmitool sel elist > "$out/operator_pull_sel.txt"
printf '\nSEL_ADDED_SINCE_BASELINE\n';diff -u "$out/sel_before.txt" "$out/operator_pull_sel.txt" || true