#!/bin/bash
set -u
export LC_ALL=C
base=/root/ps3cli_erase_patrol_20261013_1728
printf '\nEVENTS_HELP\n'
ps3cli /c1 show events help
printf '\nPATROL_START_COMMAND\n'
ps3cli /c1 start patrolread 2>&1 | tee "$base/work/patrol_start.txt"
printf '%s\n' "${PIPESTATUS[0]}" > "$base/work/patrol_start.exit"
printf '\nPATROL_PAUSE_COMMAND\n'
ps3cli /c1 pause patrolread 2>&1 | tee "$base/work/patrol_pause.txt"
printf '%s\n' "${PIPESTATUS[0]}" > "$base/work/patrol_pause.exit"
sleep 2
ps3cli /c1 show patrolread > "$base/work/patrol_paused_controller.txt"
ps3cli /c1 /e65 /sall show patrolread > "$base/work/patrol_paused_drives.txt"
printf '\nPATROL_RESUME_COMMAND\n'
ps3cli /c1 resume patrolread 2>&1 | tee "$base/work/patrol_resume.txt"
printf '%s\n' "${PIPESTATUS[0]}" > "$base/work/patrol_resume.exit"
sleep 2
ps3cli /c1 show patrolread | tee "$base/work/patrol_resumed_controller.txt"
ps3cli /c1 /e65 /sall show patrolread | tee "$base/work/patrol_resumed_drives.txt"
printf '\nEVENTS_CURRENT\n'
ps3cli /c1 show events > "$base/work/controller_events_current.txt"
head -15 "$base/work/controller_events_current.txt"
