#!/bin/bash
set -u
export LC_ALL=C
date -Is
ps3cli /c1 /e65 /s10 show rebuild 2>&1 | grep -E 'Progress|Estimated|^\s*\|/c1'
