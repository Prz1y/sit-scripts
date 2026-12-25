#!/bin/bash
set -Eeuo pipefail
set -x
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e65 /s4 show all | grep -F 69HV71RF
ps3cli /c1 /e65 /s5 show all | grep -F 66JP3XUL
ps3cli /c1 /e65 /s4 start locate
ps3cli /c1 /e65 /s5 start locate
