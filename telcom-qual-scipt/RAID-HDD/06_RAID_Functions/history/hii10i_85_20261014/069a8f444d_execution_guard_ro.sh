#!/bin/bash
set -u
printf '\nGUARD_ID\n'; dmidecode -s system-serial-number
printf '\nMOUNTED_BLOCKS\n'; lsblk -b -o NAME,TYPE,SIZE,MODEL,SERIAL,MOUNTPOINTS; findmnt -rn -o SOURCE,TARGET
printf '\nPATROL_CONFIG_BASELINE\n'; ps3cli /c1 show patrolread
printf '\nBG_TASKS\n'; ps3cli /c1 /vall show bgi; ps3cli /c1 /vall show init; ps3cli /c1 /vall show cc; ps3cli /c1 /e0 /sall show erase
printf '\nTMUX_AVAILABLE\n'; command -v tmux