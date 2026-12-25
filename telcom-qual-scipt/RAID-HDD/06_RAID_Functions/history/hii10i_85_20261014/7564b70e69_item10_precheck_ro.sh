#!/bin/bash
set -u
printf 'OBSERVED_AT=';date -Is
printf '\nIDENTITY\n';dmidecode -s system-serial-number
printf '\nCONTROLLERS\n';ps3cli show
printf '\nTARGET_DISKS\n';ps3cli /c1 /e0 /sall show
printf '\nTARGET_VDS\n';ps3cli /c1 /vall show
printf '\nBACKGROUND_OPERATIONS\n';ps3cli /c1 /vall show bgi;ps3cli /c1 /e0 /sall show erase;ps3cli /c1 show patrolread