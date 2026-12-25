#!/bin/bash
set -u
date --iso-8601=seconds
printf '\nCONTROLLER_HEALTH_AND_BACKGROUND\n'
timeout 15 /usr/bin/ps3cli /call show all | awk '/^Controller [0-9]+:/{print} /Product Name|Controller Status|Auto Rebuild|Firmware Version|Patrol Read|BGI Rate|Rebuild Rate|Initialization|Consistency Check|Erase|Sanitize|Background/{print}'
for c in 1 3; do
    printf '\nC%s_BACKGROUND\n' "$c"
    timeout 8 /usr/bin/ps3cli /c$c/vall show bgi
    timeout 8 /usr/bin/ps3cli /c$c/vall show cc
    timeout 8 /usr/bin/ps3cli /c$c/vall show init
done
python3 - <<'PY'
from pathlib import Path
import json, collections, csv
r=Path('/root/hdd_vd_perf/hdd_fio_20261014_165019')
if r.exists():
    files=list(r.rglob('*.json'))
    count=collections.Counter()
    errors=[]
    devs=collections.Counter()
    for p in files:
        try:
            d=json.loads(p.read_text())
        except Exception as e:
            errors.append([str(p),type(e).__name__]);continue
        if isinstance(d,dict) and 'jobs' in d:
            count['fio_json']+=1
            for j in d['jobs']:
                count['jobs']+=1
                if j.get('error',0):errors.append([str(p),j.get('error')])
    summary=r/'summary_multi.csv'
    with summary.open() as f:
        rows=list(csv.DictReader(f))
    print('PERF_JSON_CHECK',dict(count),'errors=',errors)
    print('SUMMARY_ROWS',len(rows),'COLUMNS',list(rows[0]) if rows else [])
    print('SUMMARY_FIRST_ROW',rows[0] if rows else None)
    print('PERF_ROOT_FILES',[(p.name,p.stat().st_size) for p in r.iterdir() if p.is_file()])
    print('BASELINE_FILES',[str(p) for p in Path('/root/hdd_vd_perf').glob('baseline*/*')])
    for p in (Path('/root/hdd_vd_perf/pd_after.txt'),):
        print('PD_AFTER_EXISTS',p.exists())
PY
if [ -f /root/ps3cli_item10_os_85_20261014/STATUS.txt ]; then
    printf '\nITEM10_SAVED_STATUS\n'
    cat /root/ps3cli_item10_os_85_20261014/STATUS.txt
fi
