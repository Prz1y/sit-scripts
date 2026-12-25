#!/bin/bash
set -uo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run(){ printf '\nCOMMAND='; printf '%q ' "$@"; printf '\n'; "$@"; printf 'EXIT_CODE=%s\n' "$?"; }
run ps3cli /c1 /v0 start cc help
run ps3cli /c1 /v0 start init help
run ps3cli /c1 /fall import help
run ps3cli /c1 show events help
run ps3cli /c1 show termlog help
run ps3cli /c1 show smartlog help
run ps3cli /c0 get snapshot help
run ps3cli /c1 /pall show all help
run ps3cli /c1 start patrolread help
run ps3cli /c1 /e0 /s0 show all
run ps3cli /c1 /e0 /s1 show all
