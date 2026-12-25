#!/bin/bash
set -u
date --iso-8601=seconds
printf '\nPATROL\n'
timeout 10 /usr/bin/ps3cli /call show patrolread
if [ -d /root/hdd_vd_perf ]; then
    printf '\nERASE_TARGET\n'
    timeout 10 /usr/bin/ps3cli /c1/e65/s6 show erase
    printf '\nERASE_LOG_FILES\n'
    find /root/ps3cli_erase_only_20261014_0900 -maxdepth 2 -type f -printf '%s %p\n' 2>/dev/null | head -n 20
    printf '\nPERFORMANCE_ERROR_COUNTER_COMPARISON\n'
    python3 - <<'PY'
from pathlib import Path
import re, json
root=Path('/root/hdd_vd_perf/baseline_20261014_1647')
def extract(p):
    rows={}
    drive=None
    for line in p.read_text(errors='replace').splitlines():
        m=re.match(r'\s*Drive\s+(/c\d+/e\d+/s\d+)',line)
        if m:drive=m.group(1)
        m=re.match(r'\s*(Media Error Count|Other Error Count|Predictive Failure Count)\s*=\s*(\d+)',line)
        if m:rows[(drive,m.group(1))]=int(m.group(2))
    return rows
a=extract(root/'pd_before.txt');b=extract(root/'pd_after.txt')
print('COUNTER_FIELDS_BEFORE',len(a),'AFTER',len(b))
print('COUNTER_DIFFS',json.dumps([{'drive':k[0],'counter':k[1],'before':v,'after':b.get(k),'delta':b[k]-v if k in b else None} for k,v in a.items() if b.get(k)!=v]))
print('NONZERO_BASELINE',json.dumps([{'drive':k[0],'counter':k[1],'value':v} for k,v in a.items() if v]))
PY
fi
