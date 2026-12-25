#!/bin/bash
set -u
base=/root/ps3cli_item09_spare_85_20261014_1053
mkdir -p "$base/restoration"
printf 'OBSERVED_AT=';date -Is
ps3cli /c1 /e0 /s0 show all > "$base/restoration/reinsert_target_before.txt"
printf '\nTARGET\n';grep -E '\|0:0|SN *=' "$base/restoration/reinsert_target_before.txt"
printf '\nCURRENT_VDS\n';ps3cli /c1 /vall show
printf '\nREBUILD_STATE\n';ps3cli /c1 /e0 /s2 show rebuild
printf '\nFOREIGN\n';ps3cli /c1 /fall show all > "$base/restoration/foreign_before.txt";cat "$base/restoration/foreign_before.txt"