#!/bin/bash
set -u
out=/root/ps3cli_item09_os_85_20261014_round2/cases/rebuild_physical_pull
printf 'OBSERVED_AT=';date -Is
printf '\nMONITOR_STATE\n';cat "$out/STATUS.txt"
printf '\nMONITOR_RESULT\n';if [[ -f "$out/result.txt" ]];then cat "$out/result.txt";fi
printf '\nRUNNING_EVIDENCE\n';if [[ -f "$out/rebuild_running.txt" ]];then cat "$out/rebuild_running.txt";else echo RUNNING_STATE_NOT_CAPTURED_YET;fi
printf '\nCURRENT_VD\n';ps3cli /c1 /v1 show
printf '\nCURRENT_TARGET_PD\n';ps3cli /c1 /e0 /s0 show
printf '\nCURRENT_REBUILD\n';ps3cli /c1 /e0 /s0 show rebuild
printf '\nSEL_ADDED\n';ipmitool sel elist > "$out/operator_reinsert_sel.txt";diff -u "$out/sel_before.txt" "$out/operator_reinsert_sel.txt" || true