#!/bin/bash
set -u
printf 'OBSERVED_AT=';date -Is
printf '\nIDENTITY\n';dmidecode -s system-serial-number
printf '\nCURRENT_VDS\n';ps3cli /c1 /vall show all
printf '\nCURRENT_DISKS\n';ps3cli /c1 /e0 /sall show
printf '\nHOTSPARE_INTERFACE\n';ps3cli /c1 /e0 /s2 add hotsparedrive help
printf '\nBGI\n';ps3cli /c1 /vall show bgi
printf '\nPATROL\n';ps3cli /c1 show patrolread
printf '\nMOUNTS\n';lsblk -o NAME,TYPE,SIZE,MODEL,MOUNTPOINTS