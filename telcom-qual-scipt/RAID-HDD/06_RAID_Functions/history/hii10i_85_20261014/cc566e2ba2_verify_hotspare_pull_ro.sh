#!/bin/bash
set -u
base=/root/ps3cli_item09_spare_85_20261014_1053
out="$base/rebuild"
printf 'OBSERVED_AT=';date -Is
printf '\nMONITOR_STATE\n';cat "$base/STATUS.txt"
printf '\nRESULT\n';if [[ -f "$out/result.txt" ]];then cat "$out/result.txt";fi
printf '\nCAPTURED_RUNNING_STATE\n';if [[ -f "$out/rebuild_running.txt" ]];then cat "$out/rebuild_running.txt";else echo NOT_CAPTURED_YET;fi
printf '\nCURRENT_VD\n';ps3cli /c1 /v0 show
printf '\nCURRENT_HOTSPARE\n';ps3cli /c1 /e0 /s2 show
printf '\nCURRENT_REBUILD\n';ps3cli /c1 /e0 /s2 show rebuild
printf '\nCURRENT_REMOVED_TARGET\n';ps3cli /c1 /e0 /s0 show
ipmitool sel elist > "$out/operator_pull_sel.txt"
printf '\nSEL_ADDED\n';diff -u "$out/sel_before.txt" "$out/operator_pull_sel.txt" || true