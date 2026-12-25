#!/bin/bash
set -Eeuo pipefail
export DISK_FW_ROOT=/root/disk_fw_hdparm_20261013_1515
exec > "$DISK_FW_ROOT/runner.txt" 2>&1
trap 'rc=$?; printf "%s\n" "$rc" > "$DISK_FW_ROOT/runner_exit.txt"; date -Is > "$DISK_FW_ROOT/finished.txt"' EXIT
for n in 01 02 03; do
 bash "$DISK_FW_ROOT/disk_fw_hdparm_transition.sh" "downgrade$n"
 bash "$DISK_FW_ROOT/disk_fw_hdparm_transition.sh" "upgrade$n"
done
printf 'TRANSITIONS_COMPLETE=6\nFINAL_FW=LVGAWHA2\n' > "$DISK_FW_ROOT/completion.txt"
