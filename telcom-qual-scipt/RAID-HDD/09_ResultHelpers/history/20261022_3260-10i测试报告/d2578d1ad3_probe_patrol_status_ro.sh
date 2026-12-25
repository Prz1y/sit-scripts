#!/bin/bash
set -u
export LC_ALL=C
ps3cli /c1 /e65 /sall show patrolread
ps3cli /c1 /e65 /s6 show all
ps3cli /c1 /e65 /s7 show all
