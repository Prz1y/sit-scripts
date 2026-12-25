#!/bin/bash
set -u
printf 'CURRENT_VDS\n';ps3cli /c1 /vall show all
printf '\nCURRENT_PDS\n';ps3cli /c1 /e0 /sall show
printf '\nFOREIGN\n';ps3cli /c1 /fall show
printf '\nRESTORATION_RECOVERY_STATE\n';ps3cli /c1 show all | grep -E 'Drive Groups *=|Virtual Drives Count|Missing Drives Count|Any Offline VD Cache Preserved|\|[0-9]+/'