#!/bin/bash
set -u
date --iso-8601=seconds
printf '%s\n' '=== ps3cli /call show all ==='
ps3cli /call show all
printf 'command_exit=%s\n' "$?"
printf '%s\n' '=== ps3cli /call /eall /sall show all ==='
ps3cli /call /eall /sall show all
printf 'command_exit=%s\n' "$?"
