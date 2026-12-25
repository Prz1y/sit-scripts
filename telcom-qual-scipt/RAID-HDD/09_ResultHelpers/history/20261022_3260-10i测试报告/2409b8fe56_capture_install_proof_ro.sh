#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
printf 'OBSERVATION_TIME=';date -Is
printf 'BINARY=';command -v ps3cli
printf 'REAL_PATH=';readlink -f "$(command -v ps3cli)"
sha256sum "$(readlink -f "$(command -v ps3cli)")"
ps3cli help > /tmp/ps3cli_install_help_20261013.txt
printf 'HELP_EXIT=0\n';head -5 /tmp/ps3cli_install_help_20261013.txt
ps3cli /call show all > /tmp/ps3cli_install_query_20261013.txt
printf 'QUERY_EXIT=0\n'
grep -E 'Controller [0-9]+:|Status *=|Product Name|Serial Number|Driver Name|Driver Version|Firmware Version|PCI Address|Controller Status|Virtual Drives Count|Physical Drives Count' /tmp/ps3cli_install_query_20261013.txt
printf '\nOS_PCI_CHECK\n'
lspci -Dnnk -s 0000:41:00
printf '\nFULL_VD_PROPERTIES\n'
ps3cli /c1 /vall show all
