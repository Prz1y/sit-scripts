#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then echo STOP_FIO_RUNNING_NO_CHANGE; exit 42; fi
if pgrep -x dd; then echo STOP_DD_RUNNING_NO_CHANGE; exit 43; fi
ps3cli /c1 set cacheflushint=4
ps3cli /c1 show cacheflushint
ps3cli /c1 /e65 /s4 abort locate
ps3cli /c1 /e65 /s5 abort locate
ps3cli /c1 /vall show
date -Is
