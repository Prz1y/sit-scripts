#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
ps3cli /c1 /e0 /s2 show all | grep -F PPHA391P
ps3cli /c1 /e0 /s2 set good
ps3cli /c1 /fall show all
ps3cli /c1 /fall import preview
ps3cli /c1 /e0 /s2 show
