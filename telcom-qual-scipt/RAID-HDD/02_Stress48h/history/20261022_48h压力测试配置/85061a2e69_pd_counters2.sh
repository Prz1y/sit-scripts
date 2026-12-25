#!/bin/bash
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
python3 - <<'PY'
import re
from pathlib import Path
def parse(p):
    t = Path(p).read_text(errors='replace')
    out = {}
    cur = None
    for line in t.splitlines():
        m = re.match(r'\s*Drive /c1/e65/s(\d+) - Detailed Information:', line)
        if m:
            cur = int(m.group(1)); out[cur] = [None, None, None]; continue
        if cur is None: continue
        for i, k in enumerate(('Media Error Count', 'Other Error Count', 'Predictive Failure Count')):
            mm = re.search(k + r'\s*=\s*(\d+)', line)
            if mm and out[cur][i] is None:
                out[cur][i] = int(mm.group(1))
    return {k: tuple(v) for k, v in out.items()}
a = parse('baseline/pd_after.txt')
b = parse('baseline/pd_final_props.txt')
print('PRE ', dict(sorted(a.items())))
print('POST', dict(sorted(b.items())))
diff = {s: (a.get(s), b.get(s)) for s in sorted(set(a) | set(b)) if a.get(s) != b.get(s)}
print('DIFF', diff or 'none')
print('NONZERO_POST', {s: v for s, v in b.items() if v and any(x for x in v if x)})
PY
