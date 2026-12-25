#!/bin/bash
set -u
export LC_ALL=C
date -Is
for s in 2 3; do
  echo "COMMAND: ps3cli /c1 /e0 /s$s show all"
  ps3cli /c1 /e0 /s"$s" show all
done
ps3cli /c1 /v1 show all
ps3cli /c1 show events type=latest count=20
ps3cli /c1 /e0 /s3 set good help
ps3cli /c1 /e0 /s3 insert help
ps3cli /c1 /fall show
