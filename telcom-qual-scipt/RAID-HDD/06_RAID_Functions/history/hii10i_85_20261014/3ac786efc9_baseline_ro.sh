#!/bin/bash
set -u
printf 'OBSERVED_AT='; date --iso-8601=seconds
printf '\nVD_BASELINE\n'; ps3cli /c1/vall show all
printf '\nPD_BASELINE\n'; ps3cli /c1/eall/sall show all
printf '\nSEL_BASELINE\n'; ipmitool sel elist
printf '\nBOOT_STATE\n'; ipmitool chassis status