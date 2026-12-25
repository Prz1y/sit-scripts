#!/usr/bin/env bash
# Build repo C sources/tarballs and run pure-software workload micro-smokes
# inside an isolated temporary directory (Debian and Fedora Linux CI).
#
# Usage:
#   bash .github/scripts/ci_build_and_smoke.sh --distro <debian|fedora> [--report-dir <dir>]
#
# Notes:
# - All extraction, compilation, logs, and temp workload files stay in mktemp -d
#   and are removed on exit. No files are written inside the repo tree unless
#   --report-dir points there.
# - No dependency on .git metadata, credentials, or fixed lab addresses.

set -euo pipefail

DISTRO=""
REPORT_DIR=""

usage() {
  cat <<'EOF'
Usage: bash .github/scripts/ci_build_and_smoke.sh --distro <debian|fedora> [--report-dir <dir>]

Options:
  --distro <debian|fedora>   Target distro label for report metadata/filename (required)
  --report-dir <dir>         Directory to write build-smoke-report-<distro>.json (optional)
  -h, --help                 Show this help message and exit
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --distro)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --distro requires an argument" >&2
        usage >&2
        exit 2
      fi
      DISTRO="$2"
      shift 2
      ;;
    --report-dir)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --report-dir requires an argument" >&2
        usage >&2
        exit 2
      fi
      REPORT_DIR="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case "$DISTRO" in
  debian|fedora) ;;
  *)
    echo "ERROR: --distro must be 'debian' or 'fedora' (got: '${DISTRO}')" >&2
    usage >&2
    exit 2
    ;;
esac

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ci_build_smoke.XXXXXX")"
RESULTS_JSONL="$WORK_DIR/results.jsonl"
: > "$RESULTS_JSONL"

declare -a BG_PIDS=()

stop_pid() {
  local pid="$1"
  if [[ -z "$pid" ]]; then
    return 0
  fi
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      if ! kill -0 "$pid" 2>/dev/null; then
        break
      fi
      sleep 0.2
    done
    if kill -0 "$pid" 2>/dev/null; then
      kill -9 "$pid" 2>/dev/null || true
    fi
  fi
  wait "$pid" 2>/dev/null || true
}

unregister_bg_pid() {
  local target="$1"
  local -a kept=()
  local pid
  for pid in "${BG_PIDS[@]+"${BG_PIDS[@]}"}"; do
    if [[ "$pid" != "$target" ]]; then
      kept+=("$pid")
    fi
  done
  BG_PIDS=("${kept[@]+"${kept[@]}"}")
}

cleanup() {
  local rc=$?
  local pid
  for pid in "${BG_PIDS[@]+"${BG_PIDS[@]}"}"; do
    stop_pid "$pid"
  done
  if [[ -n "${WORK_DIR:-}" && -d "$WORK_DIR" ]]; then
    rm -rf "$WORK_DIR"
  fi
  return "$rc"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

have_cmd() {
  command -v "$1" >/dev/null 2>&1
}

now_epoch_ms() {
  if have_cmd python3; then
    python3 -c 'import time; print(int(time.time() * 1000))'
  else
    date +%s000
  fi
}

elapsed_sec() {
  local start_ms="$1"
  local end_ms="$2"
  local diff_ms=$(( end_ms - start_ms ))
  if (( diff_ms < 0 )); then
    diff_ms=0
  fi
  printf '%d.%03d' "$(( diff_ms / 1000 ))" "$(( diff_ms % 1000 ))"
}

pick_loopback_port() {
  python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.bind(("127.0.0.1", 0))
    print(s.getsockname()[1])
PY
}

wait_tcp_port() {
  local host="$1"
  local port="$2"
  local server_pid="$3"
  local max_tries="${4:-50}"
  python3 - "$host" "$port" "$server_pid" "$max_tries" <<'PY'
import os
import socket
import sys
import time

host = sys.argv[1]
port = int(sys.argv[2])
pid = int(sys.argv[3])
max_tries = int(sys.argv[4])

for _ in range(max_tries):
    try:
        os.kill(pid, 0)
    except OSError:
        sys.exit(2)
    try:
        with socket.create_connection((host, port), timeout=0.2):
            sys.exit(0)
    except OSError:
        time.sleep(0.1)
sys.exit(1)
PY
}

tail_snippet() {
  local file="$1"
  local lines="${2:-12}"
  if [[ -f "$file" ]]; then
    tail -n "$lines" "$file" 2>/dev/null | tr '\r' ' '
  fi
}

record_result() {
  local name="$1"
  local category="$2"
  local source="$3"
  local status="$4"
  local duration="$5"
  local flags="$6"
  local compat_note="$7"
  local detail="$8"

  printf '[%s] %-36s %-28s (%ss) %s\n' \
    "${status^^}" "$name" "$category" "$duration" "$detail" | cut -c1-220

  python3 - "$RESULTS_JSONL" "$name" "$category" "$source" "$status" "$duration" "$flags" "$compat_note" "$detail" <<'PY'
import json
import sys

out_path, name, category, source, status, duration, flags, compat_note, detail = sys.argv[1:10]
rec = {
    "name": name,
    "category": category,
    "source": source,
    "status": status,
    "duration_sec": float(duration),
    "flags": flags,
    "compat_note": compat_note,
    "detail": detail[:1200],
}
with open(out_path, "a", encoding="utf-8") as fh:
    fh.write(json.dumps(rec, ensure_ascii=False) + "\n")
PY
}

get_jobs() {
  if have_cmd nproc; then
    nproc
  else
    echo 2
  fi
}

if ! have_cmd python3; then
  echo "ERROR: python3 is required to emit JSON reports and pick loopback ports." >&2
  exit 1
fi

BUILD_JOBS="$(get_jobs)"
echo "=== CI Build & Pure-Software Smoke (distro=$DISTRO, jobs=$BUILD_JOBS) ==="
echo "Repo root: $REPO_ROOT"
echo "Work dir : $WORK_DIR"

# --- 1. STREAM variants ---
STREAM_FLAGS="-O3 -fopenmp -DSTREAM_ARRAY_SIZE=1000000 -DNTIMES=3"
STREAM_SOURCES=(
  "stream_intel_mlc|memory-test-script/performance/perf_intel_mlc/STREAM-master/stream.c|Compiles cleanly under GCC 14/15 (-std=gnu23); note mysecond.c in the same folder is only for stream.f."
  "stream_hygon_gcc|memory-test-script/performance/hygon-stream/gcc/stream.c|Byte-identical to perf_intel_mlc/STREAM-master/stream.c; compiles cleanly under GCC 14/15 (-std=gnu23)."
  "stream_hygon_opencc|memory-test-script/performance/hygon-stream/opencc/stream.c|Byte-identical to hygon-stream/gcc/stream.c; verified with gcc in CI."
  "stream_ctyun_ddr5|memory-test-script/qualification/ctyun_ddr5_mem_suite/perf_tools/stream.c|Byte-identical to perf_intel_mlc/STREAM-master/stream.c; compiles cleanly under GCC 14/15 (-std=gnu23)."
  "stream_pc_perf_v1_10|memory-test-script/performance/pc_perf_stream_v1.10/SITLib/stream.c|Default STREAM_ARRAY_SIZE=3600000000 in source is overridden to 1000000 for CI memory limits."
)

run_stream_check() {
  local name="$1"
  local rel="$2"
  local note="$3"
  local src="$REPO_ROOT/$rel"
  local bin="$WORK_DIR/${name}"
  local log="$WORK_DIR/${name}.log"
  local t0 t1 dur
  t0="$(now_epoch_ms)"

  if ! have_cmd gcc; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$STREAM_FLAGS" "$note" "Missing required command: gcc"
    return
  fi
  if [[ ! -f "$src" ]]; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$STREAM_FLAGS" "$note" "Source file not found: $rel"
    return
  fi

  if ! gcc -O3 -fopenmp -DSTREAM_ARRAY_SIZE=1000000 -DNTIMES=3 "$src" -o "$bin" >"$log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$STREAM_FLAGS" "$note" "Compile failed: $(tail_snippet "$log")"
    return
  fi

  if ! timeout 30 "$bin" >"$log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$STREAM_FLAGS" "$note" "Runtime failed: $(tail_snippet "$log")"
    return
  fi

  local val_line
  val_line="$(grep -m1 'Solution Validates' "$log" || true)"
  t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
  if [[ -z "$val_line" ]]; then
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$STREAM_FLAGS" "$note" "Missing 'Solution Validates': $(tail_snippet "$log")"
    return
  fi
  record_result "$name" "build_and_smoke" "$rel" "pass" "$dur" "$STREAM_FLAGS" "$note" "$val_line"
}

for entry in "${STREAM_SOURCES[@]}"; do
  IFS='|' read -r s_name s_rel s_note <<< "$entry"
  run_stream_check "$s_name" "$s_rel" "$s_note"
done

# --- 2. memtester-4.3.0.tar.gz ---
run_memtester_check() {
  local name="memtester_4_3_0"
  local rel="memory-test-script/pressure/memory_pressure_linux/tools/sources/memtester-4.3.0.tar.gz"
  local archive="$REPO_ROOT/$rel"
  local dir="$WORK_DIR/memtester"
  local log="$WORK_DIR/${name}.log"
  local flags="conf-cc += -fcommon -std=gnu17; make; ./memtester 1M 1"
  local note="Legacy C requires -fcommon (GCC 10+ -fno-common default) and -std=gnu17 (GCC 15+ -std=gnu23 treats empty () fn ptr as (void)). Patched in extracted temp copy only."
  local t0 t1 dur
  t0="$(now_epoch_ms)"

  for cmd in tar gzip gcc make sed; do
    if ! have_cmd "$cmd"; then
      t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
      record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Missing required command: $cmd"
      return
    fi
  done
  if [[ ! -f "$archive" ]]; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Archive not found: $rel"
    return
  fi

  mkdir -p "$dir"
  if ! tar -xzf "$archive" -C "$dir" --no-same-owner >"$log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Extract failed: $(tail_snippet "$log")"
    return
  fi

  local src_dir="$dir/memtester-4.3.0"
  if ! (
    cd "$src_dir"
    sed -i '1s/$/ -fcommon -std=gnu17/' conf-cc
    make
  ) >"$log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Build failed: $(tail_snippet "$log")"
    return
  fi

  if ! timeout 60 "$src_dir/memtester" 1M 1 >"$log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Smoke failed: $(tail_snippet "$log")"
    return
  fi

  t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
  if ! grep -Fq 'Done.' "$log"; then
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Missing 'Done.' marker: $(tail_snippet "$log")"
    return
  fi
  record_result "$name" "build_and_smoke" "$rel" "pass" "$dur" "$flags" "$note" "memtester 1M 1 completed (Done.)"
}
run_memtester_check

# --- 3. stressapptest-1.0.11.tar.gz ---
run_stressapptest_check() {
  local name="stressapptest_1_0_11"
  local rel="memory-test-script/pressure/memory_pressure_linux/tools/sources/stressapptest-1.0.11.tar.gz"
  local archive="$REPO_ROOT/$rel"
  local dir="$WORK_DIR/stressapptest"
  local cfg_log="$WORK_DIR/${name}_configure.log"
  local make_log="$WORK_DIR/${name}_make.log"
  local run_log="$WORK_DIR/${name}_run.log"
  local flags="./configure && make -j${BUILD_JOBS}; ./src/stressapptest -s 2 -M 32 -m 1"
  local note="Ships pre-generated configure/Makefile.in; builds cleanly under GCC 14 and -std=gnu23."
  local t0 t1 dur
  t0="$(now_epoch_ms)"

  for cmd in tar gzip gcc g++ make; do
    if ! have_cmd "$cmd"; then
      t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
      record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Missing required command: $cmd"
      return
    fi
  done
  if [[ ! -f "$archive" ]]; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Archive not found: $rel"
    return
  fi

  mkdir -p "$dir"
  if ! tar -xzf "$archive" -C "$dir" --no-same-owner >"$cfg_log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Extract failed: $(tail_snippet "$cfg_log")"
    return
  fi

  local src_dir="$dir/stressapptest-1.0.11"
  if ! (cd "$src_dir" && ./configure) >"$cfg_log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Configure failed: $(tail_snippet "$cfg_log")"
    return
  fi
  if ! (cd "$src_dir" && make -j"$BUILD_JOBS") >"$make_log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Make failed: $(tail_snippet "$make_log")"
    return
  fi
  if ! timeout 60 "$src_dir/src/stressapptest" -s 2 -M 32 -m 1 >"$run_log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Smoke failed: $(tail_snippet "$run_log")"
    return
  fi

  local status_line
  status_line="$(grep -m1 'Status: PASS' "$run_log" || true)"
  t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
  if [[ -z "$status_line" ]]; then
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Missing 'Status: PASS': $(tail_snippet "$run_log")"
    return
  fi
  record_result "$name" "build_and_smoke" "$rel" "pass" "$dur" "$flags" "$note" "$status_line"
}
run_stressapptest_check

# --- 4. iperf-2.2.1.tar.gz ---
run_iperf_check() {
  local name="iperf_2_2_1"
  local rel="telcom-qual-scipt/NIC/20261106_nic_stress_suite/vendor/iperf-2.2.1.tar.gz"
  local archive="$REPO_ROOT/$rel"
  local dir="$WORK_DIR/iperf"
  local cfg_log="$WORK_DIR/${name}_configure.log"
  local make_log="$WORK_DIR/${name}_make.log"
  local srv_log="$WORK_DIR/${name}_server.log"
  local cli_log="$WORK_DIR/${name}_client.log"
  local flags="./configure && make -j${BUILD_JOBS}; loopback 127.0.0.1 -t 1"
  local note="Ships pre-generated configure/Makefile.in; builds cleanly under GCC 14 and -std=gnu23."
  local t0 t1 dur
  t0="$(now_epoch_ms)"

  for cmd in tar gzip gcc g++ make; do
    if ! have_cmd "$cmd"; then
      t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
      record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Missing required command: $cmd"
      return
    fi
  done
  if [[ ! -f "$archive" ]]; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Archive not found: $rel"
    return
  fi

  mkdir -p "$dir"
  if ! tar -xzf "$archive" -C "$dir" --no-same-owner >"$cfg_log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Extract failed: $(tail_snippet "$cfg_log")"
    return
  fi

  local src_dir="$dir/iperf-2.2.1"
  if ! (cd "$src_dir" && ./configure) >"$cfg_log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Configure failed: $(tail_snippet "$cfg_log")"
    return
  fi
  if ! (cd "$src_dir" && make -j"$BUILD_JOBS") >"$make_log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Make failed: $(tail_snippet "$make_log")"
    return
  fi

  local port srv_pid cli_rc=0
  port="$(pick_loopback_port)"
  "$src_dir/src/iperf" -s -B 127.0.0.1 -p "$port" >"$srv_log" 2>&1 &
  srv_pid=$!
  BG_PIDS+=("$srv_pid")

  if ! wait_tcp_port 127.0.0.1 "$port" "$srv_pid" 50; then
    stop_pid "$srv_pid"
    unregister_bg_pid "$srv_pid"
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Server did not listen on 127.0.0.1:${port}: $(tail_snippet "$srv_log")"
    return
  fi

  if ! timeout 20 "$src_dir/src/iperf" -c 127.0.0.1 -p "$port" -t 1 >"$cli_log" 2>&1; then
    cli_rc=$?
  fi
  stop_pid "$srv_pid"
  unregister_bg_pid "$srv_pid"

  t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
  if [[ "$cli_rc" -ne 0 ]]; then
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Client exited ${cli_rc}: $(tail_snippet "$cli_log")"
    return
  fi
  local bw_line
  bw_line="$(grep -m1 -E 'bits/sec|Bytes/sec' "$cli_log" || true)"
  if [[ -z "$bw_line" ]]; then
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Missing throughput line: $(tail_snippet "$cli_log")"
    return
  fi
  record_result "$name" "build_and_smoke" "$rel" "pass" "$dur" "$flags" "$note" "loopback:${port} | ${bw_line}"
}
run_iperf_check

# --- 5. netperf-2.7.0.tar.gz ---
run_netperf_check() {
  local name="netperf_2_7_0"
  local rel="telcom-qual-scipt/NIC/20261111_cx6_ethernet_perf/vendor/netperf-2.7.0.tar.gz"
  local archive="$REPO_ROOT/$rel"
  local dir="$WORK_DIR/netperf"
  local cfg_log="$WORK_DIR/${name}_configure.log"
  local make_log="$WORK_DIR/${name}_make.log"
  local srv_log="$WORK_DIR/${name}_server.log"
  local cli_log="$WORK_DIR/${name}_client.log"
  local cflags="-O2 -fcommon -std=gnu17 -Wno-implicit-function-declaration"
  local flags="CFLAGS='${cflags}' ./configure --disable-dependency-tracking && make -j${BUILD_JOBS}; loopback 127.0.0.1 -l 1"
  local note="Top-level dir is netperf-netperf-2.7.0. Legacy C requires -fcommon (GCC 10+), -Wno-implicit-function-declaration (GCC 14+: read/close/sendfile/splice/sched_setaffinity), and -std=gnu17 (GCC 15+ -std=gnu23 K&R/unprototyped errors)."
  local t0 t1 dur
  t0="$(now_epoch_ms)"

  for cmd in tar gzip gcc make; do
    if ! have_cmd "$cmd"; then
      t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
      record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Missing required command: $cmd"
      return
    fi
  done
  if [[ ! -f "$archive" ]]; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Archive not found: $rel"
    return
  fi

  mkdir -p "$dir"
  if ! tar -xzf "$archive" -C "$dir" --no-same-owner >"$cfg_log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Extract failed: $(tail_snippet "$cfg_log")"
    return
  fi

  local src_dir="$dir/netperf-netperf-2.7.0"
  if ! (cd "$src_dir" && CFLAGS="$cflags" ./configure --disable-dependency-tracking) >"$cfg_log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Configure failed: $(tail_snippet "$cfg_log")"
    return
  fi
  if ! (cd "$src_dir" && make -j"$BUILD_JOBS") >"$make_log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Make failed: $(tail_snippet "$make_log")"
    return
  fi

  local port srv_pid cli_rc=0
  port="$(pick_loopback_port)"
  "$src_dir/src/netserver" -D -L 127.0.0.1 -p "$port" >"$srv_log" 2>&1 &
  srv_pid=$!
  BG_PIDS+=("$srv_pid")

  if ! wait_tcp_port 127.0.0.1 "$port" "$srv_pid" 50; then
    stop_pid "$srv_pid"
    unregister_bg_pid "$srv_pid"
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "netserver did not listen on 127.0.0.1:${port}: $(tail_snippet "$srv_log")"
    return
  fi

  if ! timeout 20 "$src_dir/src/netperf" -H 127.0.0.1 -p "$port" -l 1 >"$cli_log" 2>&1; then
    cli_rc=$?
  fi
  stop_pid "$srv_pid"
  unregister_bg_pid "$srv_pid"

  t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
  if [[ "$cli_rc" -ne 0 ]]; then
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "netperf exited ${cli_rc}: $(tail_snippet "$cli_log")"
    return
  fi
  if ! grep -Fq 'TCP STREAM TEST' "$cli_log"; then
    record_result "$name" "build_and_smoke" "$rel" "fail" "$dur" "$flags" "$note" "Missing 'TCP STREAM TEST': $(tail_snippet "$cli_log")"
    return
  fi
  local summary_line
  summary_line="$(tail -n 1 "$cli_log" | tr -s ' ')"
  record_result "$name" "build_and_smoke" "$rel" "pass" "$dur" "$flags" "$note" "loopback:${port} | TCP STREAM TEST | ${summary_line}"
}
run_netperf_check

# --- 6. Pure-software workload micro-smoke: stress-ng ---
run_stress_ng_smoke() {
  local name="stress_ng_micro_smoke"
  local log="$WORK_DIR/${name}.log"
  local flags="--cpu 1 --vm 1 --vm-bytes 32M --timeout 2s --metrics-brief"
  local note="Pure-software CPU/VM micro-smoke using distro stress-ng package."
  local t0 t1 dur
  t0="$(now_epoch_ms)"

  if ! have_cmd stress-ng; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "workload_smoke" "distro:stress-ng" "fail" "$dur" "$flags" "$note" "Missing required command: stress-ng"
    return
  fi

  if ! timeout 30 stress-ng --cpu 1 --vm 1 --vm-bytes 32M --timeout 2s --metrics-brief >"$log" 2>&1; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "workload_smoke" "distro:stress-ng" "fail" "$dur" "$flags" "$note" "stress-ng failed: $(tail_snippet "$log")"
    return
  fi

  t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
  record_result "$name" "workload_smoke" "distro:stress-ng" "pass" "$dur" "$flags" "$note" "$(tail -n 1 "$log" | tr -s ' ')"
}
run_stress_ng_smoke

# --- 7. Pure-software workload micro-smoke: fio (psync + direct=0 for overlayfs/tmpfs) ---
run_fio_smoke() {
  local name="fio_micro_smoke"
  local fio_file="$WORK_DIR/fio.bin"
  local fio_json="$WORK_DIR/${name}.json"
  local fio_err="$WORK_DIR/${name}.err"
  local flags="--name=ci_smoke --filename=\$WORK_DIR/fio.bin --size=16M --rw=randrw --bs=4k --iodepth=1 --numjobs=1 --time_based --runtime=2 --ioengine=psync --direct=0 --output-format=json --output=\$WORK_DIR/fio_micro_smoke.json"
  local note="Uses --ioengine=psync --direct=0 --iodepth=1 against a temp regular file in mktemp dir because container overlayfs/tmpfs may reject O_DIRECT and libaio without a block device, and iodepth>1 causes fio to emit a sync-engine note before JSON."
  local t0 t1 dur
  t0="$(now_epoch_ms)"

  if ! have_cmd fio; then
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "workload_smoke" "distro:fio" "fail" "$dur" "$flags" "$note" "Missing required command: fio"
    return
  fi

  if ! timeout 30 fio \
    --name=ci_smoke \
    --filename="$fio_file" \
    --size=16M \
    --rw=randrw \
    --bs=4k \
    --iodepth=1 \
    --numjobs=1 \
    --time_based \
    --runtime=2 \
    --ioengine=psync \
    --direct=0 \
    --output-format=json \
    --output="$fio_json" >"$fio_err" 2>&1; then
    rm -f "$fio_file"
    t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
    record_result "$name" "workload_smoke" "distro:fio" "fail" "$dur" "$flags" "$note" "fio failed: $(tail_snippet "$fio_err")"
    return
  fi
  rm -f "$fio_file"

  local parse_out parse_rc=0
  parse_out="$(python3 - "$fio_json" "$fio_err" <<'PY'
import json
import sys

json_path, err_path = sys.argv[1], sys.argv[2]
with open(json_path, "r", encoding="utf-8", errors="replace") as fh:
    raw = fh.read()
with open(err_path, "r", encoding="utf-8", errors="replace") as fh:
    err_raw = fh.read()

idx = raw.find("{")
if idx < 0:
    print(f"fio output missing JSON object; output={raw[:250]!r}; console={err_raw[:250]!r}")
    sys.exit(1)

try:
    data = json.loads(raw[idx:])
except json.JSONDecodeError as exc:
    print(f"fio JSON decode error: {exc}; output={raw[:250]!r}; console={err_raw[:250]!r}")
    sys.exit(1)

jobs = data.get("jobs") or []
if not jobs:
    print(f"fio JSON missing jobs array; console={err_raw[:250]!r}")
    sys.exit(1)
job = jobs[0]
err = job.get("error", -1)
rbytes = int((job.get("read") or {}).get("io_bytes", 0))
wbytes = int((job.get("write") or {}).get("io_bytes", 0))
print(f"error={err} read_io_bytes={rbytes} write_io_bytes={wbytes}")
if err != 0 or rbytes <= 0 or wbytes <= 0:
    sys.exit(1)
PY
)" || parse_rc=$?

  t1="$(now_epoch_ms)"; dur="$(elapsed_sec "$t0" "$t1")"
  if [[ "$parse_rc" -ne 0 ]]; then
    record_result "$name" "workload_smoke" "distro:fio" "fail" "$dur" "$flags" "$note" "fio validation failed: ${parse_out}"
    return
  fi
  record_result "$name" "workload_smoke" "distro:fio" "pass" "$dur" "$flags" "$note" "$parse_out"
}
run_fio_smoke

# --- 8. Explicit exclusions (vendor toolchain & out-of-tree kernel module) ---
record_result \
  "crypto_card_sdf_api_suite" \
  "skipped_vendor_toolchain" \
  "universal-script/crypto_card_sdf_api_suite/csm_sdf_api_suite_auditfix.c" \
  "skipped" \
  "0.000" \
  "N/A (requires -I/usr/local/include/qcsm-sdf -L/usr/local/lib -lcsmsdf_shared)" \
  "Includes vendor headers sdf/sdf_func.h, sdf/sdfe_func.h, sdf/sgd_const.h, sdf/sdf_blob.h per run_api_suite.sh." \
  "Vendor SDF headers/library not present in standard CI containers."

record_result \
  "kkmmap_kernel_module_eccmem" \
  "excluded_hardware_or_kernel" \
  "memory-test-script/ecc/common-all-all-server-hw-eccmem/kkmmap/*.c" \
  "skipped" \
  "0.000" \
  "N/A (out-of-tree kbuild: obj-m := kkmmap.o)" \
  "kkmmap.c includes <linux/module.h> and builds against /lib/modules/\$(uname -r)/build; memmap.c is its /dev mmap companion." \
  "Kernel headers/target hardware module build intentionally excluded from container CI."

record_result \
  "kkmmap_kernel_module_pressure_copy" \
  "excluded_hardware_or_kernel" \
  "memory-test-script/pressure/memory_pressure_linux/tools/eccmem/kkmmap/*.c" \
  "skipped" \
  "0.000" \
  "N/A (out-of-tree kbuild: obj-m := kkmmap.o)" \
  "Bundled copy of the kkmmap kernel module and memmap.c companion." \
  "Kernel headers/target hardware module build intentionally excluded from container CI."

# --- 9. Emit JSON report and optional GitHub Step Summary ---
if [[ -n "$REPORT_DIR" ]]; then
  mkdir -p "$REPORT_DIR"
  REPORT_PATH="$REPORT_DIR/build-smoke-report-${DISTRO}.json"
else
  REPORT_PATH="$WORK_DIR/build-smoke-report-${DISTRO}.json"
fi

REPORT_EXIT=0
python3 - "$RESULTS_JSONL" "$REPORT_PATH" "$DISTRO" "${GITHUB_STEP_SUMMARY:-}" <<'PY' || REPORT_EXIT=$?
import datetime
import json
import os
import platform
import shutil
import subprocess
import sys

jsonl_path, report_path, distro, summary_path = sys.argv[1:5]

def first_line(cmd):
    if not shutil.which(cmd[0]):
        return "missing"
    try:
        out = subprocess.check_output(cmd, stderr=subprocess.STDOUT, text=True, timeout=5)
        for line in out.splitlines():
            s = line.strip()
            if s:
                return s
    except Exception as exc:
        return f"error: {exc}"
    return "unknown"

os_pretty = distro
try:
    with open("/etc/os-release", "r", encoding="utf-8") as fh:
        for line in fh:
            if line.startswith("PRETTY_NAME="):
                os_pretty = line.split("=", 1)[1].strip().strip('"')
                break
except OSError:
    pass

checks = []
with open(jsonl_path, "r", encoding="utf-8") as fh:
    for line in fh:
        line = line.strip()
        if line:
            checks.append(json.loads(line))

passed = sum(1 for c in checks if c["status"] == "pass")
failed = sum(1 for c in checks if c["status"] == "fail")
skipped_vendor = sum(1 for c in checks if c["category"] == "skipped_vendor_toolchain")
excluded_hw = sum(1 for c in checks if c["category"] == "excluded_hardware_or_kernel")
exit_code = 0 if failed == 0 else 1

report = {
    "schema_version": 1,
    "script": ".github/scripts/ci_build_and_smoke.sh",
    "distro": distro,
    "timestamp_utc": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "environment": {
        "os_pretty_name": os_pretty,
        "kernel": platform.release(),
        "arch": platform.machine(),
        "nproc": os.cpu_count() or 1,
        "gcc": first_line(["gcc", "--version"]),
        "gxx": first_line(["g++", "--version"]),
        "python3": first_line(["python3", "--version"]),
        "fio": first_line(["fio", "--version"]),
        "stress_ng": first_line(["stress-ng", "--version"]),
    },
    "summary": {
        "total": len(checks),
        "passed": passed,
        "failed": failed,
        "skipped_vendor_toolchain": skipped_vendor,
        "excluded_hardware_or_kernel": excluded_hw,
        "exit_code": exit_code,
    },
    "checks": checks,
}

with open(report_path, "w", encoding="utf-8") as fh:
    json.dump(report, fh, indent=2, ensure_ascii=False)
    fh.write("\n")

lines = [
    f"### Build & Workload Smoke ({distro})",
    "",
    f"- OS: `{os_pretty}` | GCC: `{report['environment']['gcc']}`",
    f"- Passed: **{passed}** | Failed: **{failed}** | Skipped (vendor toolchain): **{skipped_vendor}** | Excluded (hardware/kernel): **{excluded_hw}**",
    "",
    "| Check | Category | Status | Time (s) | Detail |",
    "| --- | --- | --- | ---: | --- |",
]
for c in checks:
    detail = c["detail"].replace("|", "\\|").replace("\n", " ")
    if len(detail) > 120:
        detail = detail[:117] + "..."
    lines.append(f"| `{c['name']}` | `{c['category']}` | `{c['status']}` | {c['duration_sec']:.3f} | {detail} |")
lines.append("")
md = "\n".join(lines) + "\n"

if summary_path:
    with open(summary_path, "a", encoding="utf-8") as fh:
        fh.write(md)

print(f"=== Summary: passed={passed} failed={failed} skipped_vendor={skipped_vendor} excluded_hw_kernel={excluded_hw} ===")
if summary_path:
    print(f"Appended summary to {summary_path}")
print(f"Report written: {report_path}")
sys.exit(exit_code)
PY

if [[ -n "$REPORT_DIR" ]]; then
  echo "Persisted JSON report to: $REPORT_PATH"
fi

exit "$REPORT_EXIT"
