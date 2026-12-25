#!/bin/bash
set -u
export LC_ALL=C
date -Is
echo 'COMMAND: ps3cli /c1 /e65 /sall show'
ps3cli /c1 /e65 /sall show
echo 'COMMAND: ps3cli /c1 /v0 show all'
ps3cli /c1 /v0 show all
echo 'COMMAND: ps3cli /c1 show preservedcache'
ps3cli /c1 show preservedcache
echo 'COMMAND: ps3cli /c1 show events'
ps3cli /c1 show events
