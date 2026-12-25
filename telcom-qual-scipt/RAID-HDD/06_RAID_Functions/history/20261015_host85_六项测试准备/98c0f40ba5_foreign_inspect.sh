#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
case_dir=/root/raid10i_sixcases_20261015/15_foreign
exec > >(tee "$case_dir/inserted_terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run inserted_pds ps3cli /c1 /e0 /sall show all
grep -q 'SN *= *PPH9YBXP' "$case_dir/inserted_pds.txt" || exit 45
grep -q 'SN *= *PPHA8U6P' "$case_dir/inserted_pds.txt" || exit 45
run foreign_configuration ps3cli /c1 /fall show all
run foreign_import_preview ps3cli /c1 /fall import preview
run insertion_events ps3cli /c1 show events type=latest count=20
echo FOREIGN_PREVIEW_CAPTURED
