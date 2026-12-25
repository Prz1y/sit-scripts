#!/bin/bash
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
python3 - <<'PY'
import re
from pathlib import Path
def parse(p):
    t = Path(p).read_text(errors='replace')
    out = {}
    for m in re.finditer(r'Drive /c1/e65/s(\d+).*?(?=Drive /c1/e65/s\d+|$)', t, re.S):
        slot = int(m.group(1)); blk = m.group(0)
        def g(k):
            mm = re.search(k + r'\s*=\s*(\d+)', blk); return int(mm.group(1)) if mm else None
        out[slot] = (g('Media Error Count'), g('Other Error Count'), g('Predictive Failure Count'))
    return out
a = parse('baseline/pd_after.txt')
b = parse('baseline/pd_final_props.txt')
print('PRE  (media/other/pred):', a)
print('POST (media/other/pred):', b)
print('SLOTS_PRE', sorted(a), 'SLOTS_POST', sorted(b))
for s in sorted(set(a) | set(b)):
    if a.get(s) != b.get(s):
        print('DELTA', s, a.get(s), '->', b.get(s))
print('NONZERO_POST', {s: v for s, v in b.items() if v and any(x for x in v)})
PY
date -Is
