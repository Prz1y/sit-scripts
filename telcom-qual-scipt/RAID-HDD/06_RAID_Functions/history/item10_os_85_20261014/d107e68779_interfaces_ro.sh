#!/bin/bash
set -u
printf 'STATE_INTERFACES\n';ps3cli /c1 /e0 /s0 set help
printf '\nHOTSPARE_INTERFACE\n';ps3cli /c1 /e0 /s2 add hotsparedrive help
printf '\nCONTROLLER_STATE_OPTIONS\n';ps3cli /c1 set help