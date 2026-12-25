#!/bin/bash
set -u
export LC_ALL=C
date -Is
echo 'COMMAND: ps3cli /c1 /e0 /sall show'
ps3cli /c1 /e0 /sall show
echo 'COMMAND: ps3cli /c1 /vall show'
ps3cli /c1 /vall show
echo 'COMMAND: ps3cli /c3 /eall /sall show'
ps3cli /c3 /eall /sall show
echo 'COMMAND: ps3cli /c3 /vall show'
ps3cli /c3 /vall show
