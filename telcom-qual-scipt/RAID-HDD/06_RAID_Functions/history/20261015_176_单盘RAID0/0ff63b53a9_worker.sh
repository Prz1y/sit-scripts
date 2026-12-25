#!/usr/bin/env bash
set -uo pipefail
cd /root/hdd_12raid0_20261015 || exit 1
printf 'START=%s\n' "$(date -Is)" > state.txt
bash hdd_fio_test.sh smoke.conf > smoke.log 2>&1
smoke_rc=$?
printf 'SMOKE_SCRIPT_EXIT_CODE=%s\n' "$smoke_rc" >> state.txt
[[ $smoke_rc == 0 ]] || exit 10
smoke_dir=$(sed -n 's/.*result dir: //p' smoke.log | head -n 1)
python3 - "$smoke_dir" <<'PY' > smoke_verdict.txt 2>&1
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
files = sorted((root/'json').glob('multi_seqread_bs1m_nj2_qd32_*.json'))
assert len(files) == 12, len(files)
total = 0
for file in files:
    jobs = json.loads(file.read_text())['jobs']
    assert jobs and all(j['error'] == 0 for j in jobs), file
    bw = sum(j['read'].get('bw_bytes', j['read']['bw']*1024) for j in jobs)
    assert bw > 0, file
    total += bw
    print(file.name, 'MB/s=%.3f' % (bw/1e6))
assert not (root/'logs/failed_points.txt').exists()
print('SMOKE_PASS: 12/12 readable, zero fio errors; aggregate MB/s=%.3f' % (total/1e6))
PY
gate_rc=$?
printf 'SMOKE_GATE_EXIT_CODE=%s\n' "$gate_rc" >> state.txt
[[ $gate_rc == 0 ]] || exit 11
ps3cli /c1 /e65 /sall show all > baseline/pd_after_smoke.txt
printf 'FORMAL_START=%s\n' "$(date -Is)" >> state.txt
monitor=''
if command -v iostat >/dev/null 2>&1; then
    iostat -dx 10 > baseline/iostat_during.txt 2>&1 & monitor=$!
fi
bash hdd_fio_test.sh hdd_12raid0.conf > formal.log 2>&1
rc=$?
[[ -z "$monitor" ]] || kill "$monitor" 2>/dev/null
printf 'FORMAL_SCRIPT_EXIT_CODE=%s\n' "$rc" >> state.txt
ps3cli /c1 /e65 /sall show all > baseline/pd_after.txt
ps3cli /c1 /vall show all > baseline/vd_after.txt
dmesg -T > baseline/dmesg_after.txt
if command -v ipmitool >/dev/null 2>&1; then ipmitool sel elist > baseline/sel_after.txt 2>&1; fi
printf 'FINISHED=%s\n' "$(date -Is)" >> state.txt
exit "$rc"
