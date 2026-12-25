#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e0 /s3 show all | grep -F PPH9YENP
ps3cli /c1 /e0 /s3 set online force
ps3cli /c1 /e0 /sall show
ps3cli /c1 /vall show
ps3cli /c1 /v1 show all
ps3cli /c1 show cacheflushint
date -Is
