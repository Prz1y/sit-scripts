#!/bin/bash
set -u
date -Is
stat -c '%n %s bytes' /home/raid10i_supercap_20261020/cardA/in_1
ps -eo pid,ppid,etimes,comm,args | awk '$4 ~ /^(cat|sshd)$/ {print}'
