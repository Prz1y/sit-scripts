#!/bin/bash
set -uo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
date -Is
run(){ printf '\nCOMMAND='; printf '%q ' "$@"; printf '\n'; "$@"; printf 'EXIT_CODE=%s\n' "$?"; }
run ps3cli /c1 /bbu show all
run ps3cli /c0 /bbu show all
run ps3cli /c3 /bbu show all
run ps3cli /c1 /bbu show status
run ps3cli /c1 show cacheflushint
run ps3cli /c1 /vall show autobgi
run ps3cli /c1 add vd help
run ps3cli /c1 show preservedcache help
run ps3cli /c1 /bbu show help
