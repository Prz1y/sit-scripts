#!/bin/bash
set -euo pipefail
src=/home/root/202511261
dst=/home/root/202511261_pre_REBOOT_20261030_171300
test -d "$src/cycle_test"
test ! -e "$dst"
mv "$src" "$dst"
test ! -e "$src"
test -d "$dst/cycle_test"
printf 'RENAMED_FROM=%s\nRENAMED_TO=%s\n' "$src" "$dst"
find "$dst" -maxdepth 2 -type f -printf '%s %p\n' | wc -l