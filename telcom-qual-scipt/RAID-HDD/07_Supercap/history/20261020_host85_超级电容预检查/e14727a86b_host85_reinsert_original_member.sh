#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e0 /s3 show all | grep -F PPH9YENP
ps3cli /c1 /v1 show all | grep -F 22f0000155910576
ps3cli /c1 /e0 /s3 insert dg=1 array=0 row=0
ps3cli /c1 /e0 /s3 show
ps3cli /c1 /vall show
