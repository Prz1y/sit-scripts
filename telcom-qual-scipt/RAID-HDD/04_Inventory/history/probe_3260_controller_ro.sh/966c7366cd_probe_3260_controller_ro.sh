#!/bin/bash
set -u
printf '%s\n' '=== CONTROLLER_C0 ==='
ps3cli /c0 show all 2>&1
printf '%s\n' '=== CONTROLLER_C1 ==='
ps3cli /c1 show all 2>&1
printf '%s\n' '=== END_CONTROLLER_PROBE ==='