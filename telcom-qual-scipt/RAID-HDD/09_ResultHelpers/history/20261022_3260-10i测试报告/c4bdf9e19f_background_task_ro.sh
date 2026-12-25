#!/bin/bash
set -u
export LC_ALL=C
date -Is
ps3cli /c1 /v2 show all
ps3cli /c1 /vall show bgi
ps3cli /c1 /vall show init
ps3cli /c1 /vall show cc
printf '\nBMC_NETWORK\n'
ipmitool lan print 1 | sed -n '/IP Address Source/p;/IP Address  *:/p'
printf '\nSYSTEM_CLOCK\n'; date -Is
