#!/bin/bash
set -Eeuo pipefail
export FW_TEST_ROOT=/root/fw10i_20261013_1058
exec > "$FW_TEST_ROOT/runner.txt" 2>&1
trap 'rc=$?; printf "%s\n" "$rc" > "$FW_TEST_ROOT/runner_exit.txt"; date -Is > "$FW_TEST_ROOT/finished.txt"' EXIT
for n in 01 02 03; do
 bash "$FW_TEST_ROOT/fw_transition.sh" "downgrade$n"
 bash "$FW_TEST_ROOT/fw_transition.sh" "upgrade$n"
done
printf 'TRANSITIONS_COMPLETE=6\nFINAL_FIRMWARE=2.7.0.22\n' > "$FW_TEST_ROOT/completion.txt"
