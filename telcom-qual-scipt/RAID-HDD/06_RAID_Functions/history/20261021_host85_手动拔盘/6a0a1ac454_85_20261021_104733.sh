#!/bin/bash
set -u
export LC_ALL=C
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
ps3cli /c1 /e0 /sall show
ps3cli /c1 /v0 show
ps3cli /c1 /e0 /s0 show rebuild
ps3cli /c1 show events type=latest count=10
date -Is
