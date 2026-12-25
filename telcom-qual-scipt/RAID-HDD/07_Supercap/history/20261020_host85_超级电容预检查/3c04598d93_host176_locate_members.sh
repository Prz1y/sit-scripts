#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e65 /s4 start locate
ps3cli /c1 /e65 /s5 start locate
