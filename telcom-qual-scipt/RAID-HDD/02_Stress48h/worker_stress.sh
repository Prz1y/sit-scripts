#!/usr/bin/env bash
# 48h 压力轮 worker：冒烟（4 设备）→ 冒烟判定 → 正式 48h 矩阵 → 结束后快照。
set -uo pipefail
cd /root/hdd_stress_20261022 || exit 1
printf 'START=%s\n' "$(date -Is)" > state.txt
bash hdd_fio_test.sh smoke_stress.conf > smoke.log 2>&1
smoke_rc=$?
printf 'SMOKE_SCRIPT_EXIT_CODE=%s\n' "$smoke_rc" >> state.txt
[[ $smoke_rc == 0 ]] || exit 10
smoke_dir=$(sed -n 's/.*result dir: //p' smoke.log | head -n 1)
python3 - "$smoke_dir" <<'PY' > smoke_verdict.txt 2>&1
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
files = sorted((root/'json').glob('multi_seqread_bs1m_nj2_qd32_*.json'))
assert len(files) == 4, len(files)
total = 0
for file in files:
    jobs = json.loads(file.read_text())['jobs']
    assert jobs and all(j['error'] == 0 for j in jobs), file
    bw = sum(j['read'].get('bw_bytes', j['read']['bw']*1024) for j in jobs)
    assert bw > 0, file
    total += bw
    print(file.name, 'MB/s=%.3f' % (bw/1e6))
assert not (root/'logs/failed_points.txt').exists()
print('SMOKE_PASS: 4/4 readable, zero fio errors; aggregate MB/s=%.3f' % (total/1e6))
PY
gate_rc=$?
printf 'SMOKE_GATE_EXIT_CODE=%s\n' "$gate_rc" >> state.txt
[[ $gate_rc == 0 ]] || exit 11
ps3cli /c1 /e65 /sall show > baseline/pd_after_smoke.txt 2>&1
printf 'FORMAL_START=%s\n' "$(date -Is)" >> state.txt
monitor=''
if command -v iostat >/dev/null 2>&1; then
    iostat -dx 30 > baseline/iostat_during.txt 2>&1 & monitor=$!
fi
bash hdd_fio_test.sh hdd_stress_48h_4raid.conf > formal.log 2>&1
rc=$?
[[ -z "$monitor" ]] || kill "$monitor" 2>/dev/null
printf 'FORMAL_SCRIPT_EXIT_CODE=%s\n' "$rc" >> state.txt
ps3cli /c1 /vall show all > baseline/vd_final.txt 2>&1
ps3cli /c1 /e65 /sall show > baseline/pd_final.txt 2>&1
dmesg -T > baseline/dmesg_after.txt 2>/dev/null || true
for d in sdb sdc sdd sde; do
  smartctl -a "/dev/$d" > "baseline/smart_after_$d.txt" 2>&1 || true
done
printf 'FINISHED=%s\n' "$(date -Is)" >> state.txt
exit "$rc"
