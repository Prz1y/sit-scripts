#!/bin/bash
set -eu
export LC_ALL=C
base=/root/ps3cli_remaining_20261014
printf '\nCONTROLLER_SET_HELP\n';cat "$base/work/controller_set_help.txt"
printf '\nERASE_FULL_HELP\n';ps3cli /c1 /e65 /s7 start erase simple help
printf '\nSANITIZE_FULL_HELP\n';ps3cli /c1 /e65 /s7 start sanitize overwrite help
printf '\nREMOTE_TOOL_DOCUMENTS\n'
find /home /opt /usr/share/doc -maxdepth 4 -type f \( -iname '*ps3cli*' -o -iname '*raid*pdf' -o -iname '*cli*pdf' \) -print 2>/dev/null | head -50