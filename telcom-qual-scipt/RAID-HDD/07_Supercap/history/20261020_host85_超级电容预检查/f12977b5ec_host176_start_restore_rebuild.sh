#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /e65 /s4 show all | grep -F 69HV71RF
ps3cli /c1 /e65 /s4 start rebuild
ps3cli /c1 /e65 /s4 show rebuild
ps3cli /c1 /v0 show
date -Is
