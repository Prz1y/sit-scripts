#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf '\n== SLOT 4 CURRENT ==\n'; ps3cli /c1 /e0 /s4 show all
printf '\n== SLOT 4 JBOD HELP ==\n'; ps3cli /c1 /e0 /s4 set jbod help
printf '\n== SLOT 4 GOOD HELP ==\n'; ps3cli /c1 /e0 /s4 set good help
printf '\n== RECENT CONTROLLER EVENTS ==\n'; ps3cli /c1 show events type=latest count=20
printf '\n== RECENT SEL ==\n'; ipmitool sel elist | tail -20