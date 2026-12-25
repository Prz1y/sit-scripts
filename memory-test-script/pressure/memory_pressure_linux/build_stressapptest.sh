#!/usr/bin/env bash
# Build the pinned upstream release inside this project; never install system-wide.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
root=$PWD
python_bin=${PYTHON_BIN:-python3}
if [[ -z ${PYTHON_BIN:-} && -x "$PWD/.venv/bin/python3" ]]; then python_bin="$PWD/.venv/bin/python3"; fi
for cmd in python3 gcc g++ make tar sha256sum flock; do
    command -v "$cmd" >/dev/null || { echo "BLOCKED: missing build command $cmd"; exit 2; }
done
# Reuse target identity and occupancy checks before adding compiler load.
"$python_bin" memory_suite.py preflight --case memtester
exec {lock_fd}>/run/lock/memory_suite.lock
flock -n "$lock_fd" || { echo 'BLOCKED: another memory suite operation owns the host'; exit 2; }
if [[ -e build/stressapptest-1.0.11 ]]; then
    echo 'BLOCKED: build/stressapptest-1.0.11 already exists; preserve and inspect the existing build'
    exit 2
fi
mkdir -p build_logs build
stamp=$(date +%Y%m%d_%H%M%S)
log="$root/build_logs/${stamp}_stressapptest_1.0.11.log"
exit_record="$root/build_logs/${stamp}_stressapptest_1.0.11_exit.txt"
exec > >(tee "$log") 2>&1
trap 'build_rc=$?; printf "%s\n" "$build_rc" > "$exit_record"' EXIT
"$python_bin" - <<'PY'
import hashlib,json
from pathlib import Path
p=Path('tools/sources/stressapptest-1.0.11.tar.gz')
metadata=json.loads(p.with_name('stressapptest-1.0.11.provenance.json').read_text())
assert hashlib.sha256(p.read_bytes()).hexdigest()==metadata['sha256'], 'Source checksum mismatch'
print('Verified source:',metadata['source_url'],metadata['sha256'])
PY
jobs=${BUILD_JOBS:-4}
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo 'BLOCKED: BUILD_JOBS must be a positive integer'; exit 2; }
echo 'Command: tar -xzf tools/sources/stressapptest-1.0.11.tar.gz -C build --no-same-owner'
tar -xzf tools/sources/stressapptest-1.0.11.tar.gz -C build --no-same-owner
cd build/stressapptest-1.0.11
echo 'Command: ./configure'
./configure
echo "Command: make -j $jobs"
make -j "$jobs"
echo 'Command: ./src/stressapptest -h'
./src/stressapptest -h > "$root/build_logs/${stamp}_stressapptest_version.txt" 2>&1
grep -Fq 'SAT revision 1.0.11' "$root/build_logs/${stamp}_stressapptest_version.txt"
sha256sum src/stressapptest > "$root/build_logs/${stamp}_stressapptest_binary.sha256"
echo "BUILT: $PWD/src/stressapptest"
echo 'No stress workload was started. Run the case preflight and smoke before formal testing.'
