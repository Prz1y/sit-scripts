#!/bin/bash
set -u
for c in 0 1; do
  printf '=== CONTROLLER_%s_SUMMARY ===\n' "$c"
  ps3cli "/c$c" show all 2>&1 | grep -E '^(Controller [0-9]+:|[[:space:]]*Product Name[[:space:]]*=|[[:space:]]*Serial Number[[:space:]]*=|[[:space:]]*Operation Mode[[:space:]]*=|[[:space:]]*Firmware Version[[:space:]]*=|[[:space:]]*Controller Status[[:space:]]*=|[[:space:]]*BBU Status[[:space:]]*=|[[:space:]]*BBU[[:space:]]*=|[[:space:]]*Chip Temperature|[[:space:]]*Board Temperature|[[:space:]]*Drive Groups[[:space:]]*=|[[:space:]]*Missing Drives Count[[:space:]]*=|[[:space:]]*Virtual Drives Count[[:space:]]*=|[[:space:]]*Physical Drives Count[[:space:]]*=|[[:space:]]*\|[0-9]+/[0-9]+[[:space:]]*\||[[:space:]]*\|0:[0-9]+[[:space:]]*\|)'
done