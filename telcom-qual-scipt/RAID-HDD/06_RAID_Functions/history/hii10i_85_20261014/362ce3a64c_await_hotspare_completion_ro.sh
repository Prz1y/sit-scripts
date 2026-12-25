#!/bin/bash
set -u
base=/root/ps3cli_item09_spare_85_20261014_1053
out="$base/rebuild"
timeout 45 bash -c 'until test -f /root/ps3cli_item09_spare_85_20261014_1053/rebuild/result.txt; do sleep 2; done'
printf 'STATUS\n';cat "$base/STATUS.txt"
printf '\nRESULT\n';[[ ! -f "$out/result.txt" ]] || cat "$out/result.txt"
printf '\nCOMPLETED_STATE\n';[[ ! -f "$out/completed_state.txt" ]] || grep -E '^[0-9]{4}-|\|0/0|\|0:2|\|/c1/e0/s2|Drive is not found' "$out/completed_state.txt"
printf '\nSEL_ADDED\n';[[ ! -f "$out/sel_after.txt" ]] || diff -u "$out/sel_before.txt" "$out/sel_after.txt" || true