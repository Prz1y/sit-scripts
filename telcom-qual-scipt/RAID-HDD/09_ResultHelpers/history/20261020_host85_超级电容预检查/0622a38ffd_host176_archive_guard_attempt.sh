#!/bin/bash
set -Eeuo pipefail
base=/root/raid10i_supercap_20261020
[[ $(realpath "$base/write") == /root/raid10i_supercap_20261020/write ]]
printf 'GUARD_ATTEMPT_PATH=%s\n' "$(realpath "$base/write")"
[[ ! -e "$base/write/dd_exit.txt" ]]
[[ $(cat "$base/write/process_exit.txt") == 1 ]]
[[ ! -e "$base/write_guard_attempt_1" ]]
mv "$base/write" "$base/write_guard_attempt_1"
cp -p "$base/write_console.txt" "$base/write_console_guard_attempt_1.txt"
