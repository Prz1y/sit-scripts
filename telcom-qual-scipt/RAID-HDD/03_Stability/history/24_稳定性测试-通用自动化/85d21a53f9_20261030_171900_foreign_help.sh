#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf '\n== FOREIGN CONFIG ==\n'; ps3cli /c1 /fall show
printf '\n== FOREIGN CLEAR HELP ==\n'; ps3cli /c1 /fall clear help
printf '\n== FOREIGN COMMAND HELP ==\n'; ps3cli /c1 /fall help