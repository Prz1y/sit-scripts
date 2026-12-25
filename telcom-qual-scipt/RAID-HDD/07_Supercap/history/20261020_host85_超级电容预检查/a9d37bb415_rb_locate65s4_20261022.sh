#!/bin/bash
set -u
export LC_ALL=C
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
echo 'COMMAND: ps3cli /c1 /e65 /s4 start locate'
ps3cli /c1 /e65 /s4 start locate
echo "LOCATE_RC=$?"
ps3cli /c1 /e65 /s4 show all 2>&1 | grep -E '^[[:space:]]*\|65:|Locate|LED' | head -5
date -Is
