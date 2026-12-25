#!/bin/bash
set -u
export LC_ALL=C
date -Is
echo 'COMMAND: ps3cli /c1 /e65 /s4 show rebuild'
ps3cli /c1 /e65 /s4 show rebuild
echo 'COMMAND: ps3cli /c1 /v0 show'
ps3cli /c1 /v0 show
echo 'COMMAND: ps3cli /c1 /e65 /sall show'
ps3cli /c1 /e65 /sall show
