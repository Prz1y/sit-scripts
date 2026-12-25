#!/bin/bash
base=/root/ps3cli_item09_os_85_20261014_round2
printf 'RAID_PARAMETER_FAILURES\n'
for f in "$base"/cases/raid0_create_modify_delete/set_*.txt;do
 if grep -q 'Status *= *Failure' "$f" || ! grep -Eq 'Status *= *Success' "$f";then echo "FILE=$f";cat "$f";fi
done
printf 'CURRENT_RESULTS\n';for file in "$base"/cases/*/result.txt;do [[ -f $file ]] && printf '%s: %s\n' "${file%/result.txt}" "$(cat "$file")";done
printf 'LATEST\n';tail -n 12 "$base/terminal_raw.txt"
[[ ! -f "$base/script_exit.txt" ]] || cat "$base/script_exit.txt"