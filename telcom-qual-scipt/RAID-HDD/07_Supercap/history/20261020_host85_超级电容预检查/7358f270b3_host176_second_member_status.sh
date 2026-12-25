#!/bin/bash
set -u
export LC_ALL=C
date -Is
echo 'COMMAND: ps3cli /c1 /e65 /s4 show all'
ps3cli /c1 /e65 /s4 show all
echo 'COMMAND: ps3cli /c1 /v0 show all'
ps3cli /c1 /v0 show all
echo 'COMMAND: ps3cli /c1 /e65 /sall show rebuild'
ps3cli /c1 /e65 /sall show rebuild
echo 'COMMAND: ps3cli /c1 /fall show all'
ps3cli /c1 /fall show all
