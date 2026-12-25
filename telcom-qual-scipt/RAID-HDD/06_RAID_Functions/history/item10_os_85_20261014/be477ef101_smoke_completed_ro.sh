#!/bin/bash
base=/root/ps3cli_item10_os_85_20261014
printf 'SMOKE_RESULT\n';cat "$base/smoke_member_slot0/result.txt"
printf 'SESSION\n';tmux has-session -t item10_command_smoke_85 2>&1 || true
printf 'CURRENT_VDS\n';ps3cli /c1 /vall show
printf 'CURRENT_PDS\n';ps3cli /c1 /e0 /sall show