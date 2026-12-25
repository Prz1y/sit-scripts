#!/bin/bash
# ============================================================================
# HDD fio test driver - single-disk full matrix + multi-disk fixed combos
# SSD extension: SSD_PRECONDITION=1 enables per-phase full-drive preparation.
# Random workloads are grouped by BS: preparation -> reads -> writes.
# Original HDD behavior remains the default; use the SSD .conf to enable it.
#
# Test scope (per requirement sheet 2026-09, HDD):
#   single disk : seq read / seq write / rand read / rand write, full traversal
#                 bs   = 4k 8k 16k 32k 64k 128k 256k 1m
#                 nj   = 1 2 4 8
#                 qd   = 1 2 4 8 16 32 64 128 256
#                 ramp_time=30s runtime=300s   (mixed r/w: NA)
#   multi disk  : fixed bs-nj-qd combos (see MULTI_* arrays), one fio process
#                 per disk, all disks concurrent
#   raw device, direct=1, libaio; write cache (WCE) off before, restored after
#   sequential read/write with numjobs>1 add offset_increment=80G
#
# Results land in <script_dir>/hdd_fio_<timestamp>/ :
#   json/ per-point fio json (all intermediate files kept)
#   jobfile/ per-point fio job file
#   logs/ run.log env.log cache_state.log fio_stderr.log
#   tools/collect.py summary_single.csv summary_multi.csv
#   missing_points.txt HDD_test_report.xlsx
#
# usage:
#   ./hdd_fio_test.sh                                # conf: ./hdd_fio_test.conf
#   ./hdd_fio_test.sh /path/to/other.conf
#   ./hdd_fio_test.sh --resume <hdd_fio_YYYYMMDD_HHMMSS dir>
#   ./hdd_fio_test.sh --report-only <hdd_fio_YYYYMMDD_HHMMSS dir>
#
# Single phase is ~106 hours: run inside tmux. Re-running with --resume skips
# points whose json already exists.
# ============================================================================

set -o pipefail
umask 022

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONF="$SCRIPT_DIR/hdd_fio_test.conf"
RESUME_DIR=""
REPORT_ONLY=""

usage() {
    echo "usage: $0 [conf_file] [--resume RESULT_DIR] [--report-only RESULT_DIR]"
    exit 1
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --resume)      RESUME_DIR="${2:?missing arg}"; shift 2 ;;
        --report-only) REPORT_ONLY="${2:?missing arg}"; shift 2 ;;
        -h|--help)     usage ;;
        *)             CONF="$1"; shift ;;
    esac
done

# --- test matrix (defaults per requirement sheet; conf may override, e.g.
#     a smoke conf shrinks the lists; keep names in sync with the combo
#     tables inside the embedded collect.py) ---------------------------------
BS_LIST=(4k 8k 16k 32k 64k 128k 256k 1m)
NJ_LIST=(1 2 4 8)
QD_LIST=(1 2 4 8 16 32 64 128 256)
PATTERNS=(seqread seqwrite randread randwrite)

MULTI_SEQREAD=(4k:2:32 64k:2:32 256k:2:32 1m:2:32)
MULTI_SEQWRITE=(4k:2:32 64k:2:32 256k:2:32 1m:2:32)
MULTI_RANDREAD=(4k:1:1 4k:1:4 4k:1:8 4k:1:16 4k:1:32 4k:2:32 8k:1:1 8k:1:32 64k:2:32 256k:2:32 1m:2:32)
MULTI_RANDWRITE=(4k:1:1 4k:2:32 64k:2:32 256k:2:32 1m:2:32)

# --- config -----------------------------------------------------------------
if [[ -f "$CONF" ]]; then
    # shellcheck disable=SC1090
    source "$CONF"
elif [[ -z "$REPORT_ONLY" ]]; then
    echo "conf not found: $CONF"; exit 1
fi

: "${SINGLE_DISK:=}"
: "${RAMP_TIME:=30}" "${RUNTIME:=300}" "${ENGINE:=libaio}"
: "${OFFSET_INCREMENT:=80G}"
: "${RUN_SINGLE:=1}" "${RUN_MULTI:=1}"
: "${DISABLE_WRITE_CACHE:=1}" "${CACHE_STRICT:=1}"
: "${ACK_DESTRUCTIVE:=0}" "${ALLOW_MOUNTED:=0}" "${PIP_TRY_INSTALL:=1}"
: "${SSD_PRECONDITION:=0}" "${SSD_RANDOM_PRECONDITION:=loops}"

RUNLOG="/dev/null"
log() { printf '[%(%Y-%m-%d %H:%M:%S)T] %s\n' -1 "$*" | tee -a "$RUNLOG"; }
die() { log "FATAL: $*"; exit 1; }

rw_of() {
    case "$1" in
        seqread)    echo read ;;
        seqwrite)   echo write ;;
        randread)   echo randread ;;
        randwrite)  echo randwrite ;;
    esac
}

# --- state ------------------------------------------------------------------
OK_COUNT=0 SKIP_COUNT=0 FAIL_COUNT=0
FIO_PIDS=()
CACHE_CHANGED=()
CACHE_DIRTY=0
CLEANED=0

cleanup() {
    [[ $CLEANED -eq 1 ]] && return
    CLEANED=1
    local pid
    for pid in "${FIO_PIDS[@]}"; do
        [[ -n "$pid" ]] && kill "$pid" 2>/dev/null
    done
    if [[ $CACHE_DIRTY -eq 1 ]]; then
        restore_caches
        CACHE_DIRTY=0
    fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# --- jobfile ----------------------------------------------------------------
write_jobfile() { # jf section_name rw bs nj qd dev offset_increment
    local jf="$1" name="$2" rw="$3" bs="$4" nj="$5" qd="$6" dev="$7" oi="${8:-}"
    cat > "$jf" <<EOF
[global]
ioengine=${ENGINE}
direct=1
group_reporting=1
time_based=1
ramp_time=${RAMP_TIME}
runtime=${RUNTIME}
filename=${dev}

[${name}]
rw=${rw}
bs=${bs}
numjobs=${nj}
iodepth=${qd}
EOF
    [[ -n "$oi" ]] && printf 'offset_increment=%s\n' "$oi" >> "$jf"
}

json_ok() {
    [[ -s "$1" ]] || return 1
    python3 - "$1" <<'PYCHECK'
import json, sys
try:
    jobs = json.load(open(sys.argv[1])).get("jobs") or []
    assert jobs and all(j.get("error", -1) == 0 for j in jobs)
except (OSError, ValueError, AttributeError, TypeError, AssertionError):
    sys.exit(1)
PYCHECK
}

seq_oi() { # pattern nj -> echoes offset_increment or ""
    if [[ "$1" == seqread || "$1" == seqwrite ]] && [[ "$2" -gt 1 && -n "$OFFSET_INCREMENT" ]]; then
        echo "$OFFSET_INCREMENT"
    fi
}

# --- single disk phase ------------------------------------------------------
run_single() {
    local p rw bs nj qd oi name
    for p in "${PATTERNS[@]}"; do
        rw=$(rw_of "$p")
        for bs in "${BS_LIST[@]}"; do
            for nj in "${NJ_LIST[@]}"; do
                oi=$(seq_oi "$p" "$nj")
                for qd in "${QD_LIST[@]}"; do
                    name="single_${p}_bs${bs}_nj${nj}_qd${qd}"
                    run_point "$name" "$rw" "$bs" "$nj" "$qd" "$SINGLE_DISK" "$oi"
                done
            done
        done
    done
}

run_point() { # name rw bs nj qd dev offset_increment
    local name="$1" rw="$2" bs="$3" nj="$4" qd="$5" dev="$6" oi="$7"
    local json="$JSON_DIR/${name}.json"
    if json_ok "$json"; then
        log "SKIP  $name (json exists)"
        ((SKIP_COUNT++))
        return 0
    fi
    local jf="$JOBF_DIR/${name}.fio"
    write_jobfile "$jf" "$name" "$rw" "$bs" "$nj" "$qd" "$dev" "$oi"
    log "START $name dev=$dev"
    local t0=$SECONDS
    if fio "$jf" --output-format=json --output="$json" \
            >>"$LOGS/fio_stdout.log" 2>>"$LOGS/fio_stderr.log" \
            && json_ok "$json"; then
        log "DONE  $name in $((SECONDS - t0))s"
        ((OK_COUNT++))
    else
        log "FAIL  $name rc=$? see logs/fio_stderr.log"
        echo "$name dev=$dev" >> "$LOGS/failed_points.txt"
        [[ -f "$json" ]] && mv -f "$json" "${json}.bad.$SECONDS"
        ((FAIL_COUNT++))
    fi
    return 0
}

# --- multi disk phase: one fio process per disk, all concurrent -------------
run_multi() {
    local p combos rw bs nj qd oi dev tag name jf json
    local only_pattern="${1:-}" only_bs="${2:-}"
    for p in "${PATTERNS[@]}"; do
        [[ -n "$only_pattern" && "$p" != "$only_pattern" ]] && continue
        case "$p" in
            seqread)   combos=("${MULTI_SEQREAD[@]}") ;;
            seqwrite)  combos=("${MULTI_SEQWRITE[@]}") ;;
            randread)  combos=("${MULTI_RANDREAD[@]}") ;;
            randwrite) combos=("${MULTI_RANDWRITE[@]}") ;;
        esac
        rw=$(rw_of "$p")
        for combo in "${combos[@]}"; do
            IFS=: read -r bs nj qd <<< "$combo"
            [[ -n "$only_bs" && "$bs" != "$only_bs" ]] && continue
            oi=$(seq_oi "$p" "$nj")
            local pids=() names=()
            for dev in "${MULTI_DISKS[@]}"; do
                tag=$(basename "$dev")
                name="multi_${p}_bs${bs}_nj${nj}_qd${qd}_${tag}"
                json="$JSON_DIR/${name}.json"
                if json_ok "$json"; then
                    log "SKIP  $name (json exists)"
                    ((SKIP_COUNT++))
                    continue
                fi
                jf="$JOBF_DIR/${name}.fio"
                write_jobfile "$jf" "$name" "$rw" "$bs" "$nj" "$qd" "$dev" "$oi"
                names+=("$name")
                log "START $name dev=$dev"
                fio "$jf" --output-format=json --output="$json" \
                    >>"$LOGS/fio_stdout.log" 2>>"$LOGS/fio_stderr.log" &
                pids+=($!)
                FIO_PIDS+=($!)
            done
            local i rc
            for i in "${!pids[@]}"; do
                wait "${pids[$i]}"; rc=$?
                name="${names[$i]}"
                json="$JSON_DIR/${name}.json"
                if [[ $rc -eq 0 ]] && json_ok "$json"; then
                    log "DONE  $name"
                    ((OK_COUNT++))
                else
                    log "FAIL  $name rc=$rc see logs/fio_stderr.log"
                    echo "$name" >> "$LOGS/failed_points.txt"
                    [[ -f "$json" ]] && mv -f "$json" "${json}.bad.$SECONDS"
                    ((FAIL_COUNT++))
                fi
            done
            FIO_PIDS=()
            [[ $SSD_PRECONDITION -eq 1 && $FAIL_COUNT -gt 0 ]] && return 1
        done
    done
    return 0
}

# --- SSD preparation (enabled by SSD .conf only) -----------------------------
run_ssd_precondition() { # seq|rand bs
    local kind="$1" bs="$2" dev tag name jf json i rc failed=0
    local prepdir="$RESULT_DIR/precondition"
    local pids=() names=()
    mkdir -p "$prepdir"
    for dev in "${MULTI_DISKS[@]}"; do
        tag=$(basename "$dev")
        name="${kind}_bs${bs}_${tag}"
        [[ "$kind" == rand ]] && name+="_${SSD_RANDOM_PRECONDITION}"
        json="$prepdir/$name.json"
        if [[ -f "$json.done" ]] && json_ok "$json"; then
            log "PREP SKIP $name (completed)"
            continue
        fi
        # Keep interrupted/failed preparation evidence before retrying.
        if [[ -e "$json" ]]; then
            mv "$json" "$json.incomplete.$(date +%Y%m%d_%H%M%S).$$"
        fi
        jf="$prepdir/$name.fio"
        cat > "$jf" <<EOF
[global]
ioengine=${ENGINE}
direct=1
group_reporting=1
filename=${dev}
size=100%
numjobs=1
iodepth=32
bs=${bs}
EOF
        if [[ "$kind" == rand && "$SSD_RANDOM_PRECONDITION" == time ]]; then
            printf 'time_based=1\nruntime=21600\n' >> "$jf"
        else
            printf 'loops=2\n' >> "$jf"
        fi
        if [[ "$kind" == seq ]]; then
            printf '[precondition]\nrw=write\n' >> "$jf"
        else
            printf '[precondition]\nrw=randwrite\nnorandommap=0\n' >> "$jf"
        fi
        names+=("$name")
        log "PREP START $name dev=$dev"
        fio "$jf" --output-format=json --output="$json" \
            >>"$LOGS/fio_stdout.log" 2>>"$LOGS/fio_stderr.log" &
        pids+=($!)
        FIO_PIDS+=($!)
    done
    # All drives must finish preparation before any performance point starts.
    for i in "${!pids[@]}"; do
        wait "${pids[$i]}"; rc=$?
        name="${names[$i]}"; json="$prepdir/$name.json"
        printf '%s\n' "$rc" > "$json.exit"
        if [[ $rc -eq 0 ]] && json_ok "$json"; then
            date --iso-8601=seconds > "$json.done"
            log "PREP DONE $name"
        else
            log "PREP FAIL $name rc=$rc"
            failed=1
        fi
    done
    FIO_PIDS=()
    return "$failed"
}

run_ssd_multi() {
    # Sequential preparation is exactly two full-drive 128k write loops.
    run_ssd_precondition seq 128k || return 1
    run_multi seqread || return 1
    run_multi seqwrite || return 1
    # Use each actual test BS; do not substitute 4k for larger random BSs.
    local combo bs prepared=' '
    for combo in "${MULTI_RANDREAD[@]}" "${MULTI_RANDWRITE[@]}"; do
        bs=${combo%%:*}
        [[ "$prepared" == *" $bs "* ]] && continue
        prepared+="$bs "
        run_ssd_precondition rand "$bs" || return 1
        run_multi randread "$bs" || return 1
        run_multi randwrite "$bs" || return 1
    done
}

# --- write cache control ----------------------------------------------------
get_wce() { # dev -> echoes 1 / 0 / UNKNOWN
    local dev="$1" out
    if command -v sdparm >/dev/null 2>&1; then
        out=$(sdparm --get=WCE "$dev" 2>/dev/null)
        if [[ -n "$out" ]]; then
            if grep -qi 'WCE' <<< "$out" && grep -Eq '[:=][[:space:]]*1' <<< "$out"; then
                echo 1; return
            elif grep -qi 'WCE' <<< "$out" && grep -Eq '[:=][[:space:]]*0' <<< "$out"; then
                echo 0; return
            fi
        fi
    fi
    if command -v hdparm >/dev/null 2>&1; then
        # hdparm prints "write cache" (older) or "write-caching" (newer)
        out=$(hdparm -W "$dev" 2>/dev/null | grep -iE 'write.?cach')
        if grep -Eq '=[[:space:]]*1' <<< "$out"; then echo 1; return; fi
        if grep -Eq '=[[:space:]]*0' <<< "$out"; then echo 0; return; fi
    fi
    echo UNKNOWN
}

set_wce() { # dev 0|1
    local dev="$1" val="$2"
    if command -v sdparm >/dev/null 2>&1 && sdparm --get=WCE "$dev" >/dev/null 2>&1; then
        if [[ $val -eq 0 ]]; then
            sdparm --clear=WCE "$dev" >/dev/null 2>&1
        else
            sdparm --set=WCE "$dev" >/dev/null 2>&1
        fi
    else
        hdparm -W"$val" "$dev" >/dev/null 2>&1
    fi
}

disable_caches() {
    [[ $DISABLE_WRITE_CACHE -eq 1 ]] || { log "cache handling disabled by conf"; return 0; }
    local dev st
    for dev in "$@"; do
        st=$(get_wce "$dev")
        echo "$(date '+%F %T') $dev before=$st" >> "$LOGS/cache_state.log"
        if [[ "$st" == "0" ]]; then
            log "$dev write cache already OFF"
            continue
        fi
        set_wce "$dev" 0
        st=$(get_wce "$dev")
        echo "$(date '+%F %T') $dev after=$st" >> "$LOGS/cache_state.log"
        if [[ "$st" == "0" ]]; then
            CACHE_CHANGED+=("$dev")
            CACHE_DIRTY=1
            log "$dev write cache OFF"
        else
            log "ERROR $dev write cache state=$st after set (see logs/cache_state.log)"
            if [[ $CACHE_STRICT -eq 1 ]]; then
                die "$dev write cache could not be turned off/verified; fix it manually or set CACHE_STRICT=0"
            fi
        fi
    done
}

restore_caches() {
    local dev st
    for dev in "${CACHE_CHANGED[@]}"; do
        set_wce "$dev" 1
        st=$(get_wce "$dev")
        echo "$(date '+%F %T') $dev restore=$st" >> "$LOGS/cache_state.log"
        if [[ "$st" == "1" ]]; then
            log "$dev write cache restored ON"
        else
            log "WARN  $dev write cache restore state=$st (check manually)"
        fi
    done
    CACHE_CHANGED=()
}

# --- preflight --------------------------------------------------------------
preflight() {
    command -v fio    >/dev/null 2>&1 || die "fio not found in PATH"
    command -v python3 >/dev/null 2>&1 || die "python3 not found (report generation needs it)"
    if [[ $DISABLE_WRITE_CACHE -eq 1 ]] && ! command -v sdparm >/dev/null 2>&1 \
            && ! command -v hdparm >/dev/null 2>&1; then
        die "need sdparm or hdparm to control the write cache"
    fi
    local d dev
    for d in "${USED_DISKS[@]}"; do
        [[ -b "$d" ]] || die "not a block device: $d"
        if [[ $ALLOW_MOUNTED -eq 0 ]] \
                && awk -v x="$d" '$1==x{f=1} END{exit !f}' /proc/mounts; then
            die "$d is mounted; umount it first (or set ALLOW_MOUNTED=1)"
        fi
    done

    {
        echo "=== env $(date '+%F %T')"
        uname -a
        fio --version
        for d in "${USED_DISKS[@]}"; do
            dev=${d##*/}
            printf '%s sizeGiB=%s rot=%s sched=%s\n' "$d" \
                "$(awk -v s="$(cat "/sys/block/$dev/size" 2>/dev/null || echo 0)" 'BEGIN{printf "%.0f", s*512/1073741824}')" \
                "$(cat "/sys/block/$dev/queue/rotational" 2>/dev/null)" \
                "$(cat "/sys/block/$dev/queue/scheduler" 2>/dev/null)"
        done
    } > "$LOGS/env.log" 2>&1

    # disk inventory consumed by the report collector
    : > "$RESULT_DIR/disks.txt"
    for d in "${USED_DISKS[@]}"; do
        dev=${d##*/}
        printf '%s|%s|%s\n' "$d" \
            "$(tr -d ' \t\r\n' < "/sys/block/$dev/device/model" 2>/dev/null || echo unknown)" \
            "$(tr -d ' \t\r\n' < "/sys/block/$dev/device/rev" 2>/dev/null || echo unknown)" \
            >> "$RESULT_DIR/disks.txt"
    done
    log "preflight OK: ${#USED_DISKS[@]} disk(s), fio $(fio --version 2>&1 | head -1)"
}

# --- report collector -------------------------------------------------------
run_collector() { # result_dir
    local rdir="$1"
    mkdir -p "$rdir/tools" "${rdir}/logs"
    if ! python3 -c 'import openpyxl' 2>/dev/null; then
        if [[ $PIP_TRY_INSTALL -eq 1 ]]; then
            timeout 90 python3 -m pip install --user -q openpyxl 2>/dev/null
        fi
        python3 -c 'import openpyxl' 2>/dev/null \
            || log "WARN openpyxl unavailable -> xlsx skipped, CSV summaries still written"
    fi
    cat > "$rdir/tools/collect.py" <<'PYCOLLECT'
#!/usr/bin/env python3
"""Collect fio JSON results into CSV summaries and a report xlsx.

Combo tables below are fallbacks for historical HDD results. New runs load
their actual configured combinations from meta.txt.
"""
import csv
import glob
import json
import os
import re
import sys

RESULT_DIR = sys.argv[1]
SINGLE_DEV = sys.argv[2] if len(sys.argv) > 2 else ""
MULTI_DISKS = [d for d in (sys.argv[3].split(",") if len(sys.argv) > 3 else []) if d]

# meta.txt overrides argv labels when regenerating an existing result dir
meta = os.path.join(RESULT_DIR, "meta.txt")
if os.path.exists(meta):
    for line in open(meta, encoding="utf-8"):
        if line.startswith("single_dev|"):
            SINGLE_DEV = line.split("|", 1)[1].strip()
        elif line.startswith("multi_disks|"):
            MULTI_DISKS = [d.strip() for d in line.split("|", 1)[1].split(",") if d.strip()]

JSON_DIR = os.path.join(RESULT_DIR, "json")

BS_LIST = ["4k", "8k", "16k", "32k", "64k", "128k", "256k", "1m"]
NJ_LIST = [1, 2, 4, 8]
QD_LIST = [1, 2, 4, 8, 16, 32, 64, 128, 256]
PATTERNS = [
    ("seqread", "Sequential Read"),
    ("seqwrite", "Sequential Write"),
    ("randread", "Random Read"),
    ("randwrite", "Random Write"),
]
MULTI = {
    "seqread": [("4k", 2, 32), ("64k", 2, 32), ("256k", 2, 32), ("1m", 2, 32)],
    "seqwrite": [("4k", 2, 32), ("64k", 2, 32), ("256k", 2, 32), ("1m", 2, 32)],
    "randread": [("4k", 1, 1), ("4k", 1, 4), ("4k", 1, 8), ("4k", 1, 16),
                 ("4k", 1, 32), ("4k", 2, 32), ("8k", 1, 1), ("8k", 1, 32),
                 ("64k", 2, 32), ("256k", 2, 32), ("1m", 2, 32)],
    "randwrite": [("4k", 1, 1), ("4k", 2, 32), ("64k", 2, 32), ("256k", 2, 32), ("1m", 2, 32)],
}
RUN_SINGLE = bool(SINGLE_DEV)
if os.path.exists(meta):
    for line in open(meta, encoding="utf-8"):
        key, _, value = line.strip().partition("|")
        if key == "run_single":
            RUN_SINGLE = value == "1"
        elif key.startswith("multi_") and key[6:] in MULTI:
            MULTI[key[6:]] = [(b, int(n), int(q)) for b, n, q in
                              (combo.split(":") for combo in value.split())]
SINGLE_RE = re.compile(r"^single_(seqread|seqwrite|randread|randwrite)_bs(.+)_nj(\d+)_qd(\d+)\.json$")
MULTI_RE = re.compile(r"^multi_(seqread|seqwrite|randread|randwrite)_bs(.+)_nj(\d+)_qd(\d+)_(.+)\.json$")


def disk_info():
    info = {}
    p = os.path.join(RESULT_DIR, "disks.txt")
    if os.path.exists(p):
        for line in open(p, encoding="utf-8"):
            parts = line.rstrip().split("|")
            if len(parts) >= 2:
                info[parts[0]] = " ".join(parts[1:])
    return info


def lat_block(job, direction):
    """Return (min, mean, max, p99.99, divisor_to_ms) or None.
    fio json keeps min/mean/max under lat_ns; percentiles only exist under
    clat_ns, so 99.99th is read from clat_ns.percentile."""
    for key, div in (("lat_ns", 1e6), ("lat_usec", 1e3), ("lat_msec", 1.0)):
        blk = job[direction].get(key)
        if blk:
            pct = job[direction].get("clat_ns", {}).get("percentile", {}).get("99.990000")
            return blk.get("min"), blk.get("mean"), blk.get("max"), pct, div
    return None


def metrics(path, pattern):
    direction = "write" if pattern.endswith("write") else "read"
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        return None
    jobs = data.get("jobs") or []
    if not jobs or any(j.get("error", -1) != 0 for j in jobs):
        return None
    try:
        iops = sum(j[direction]["iops"] for j in jobs)
        bw = sum(j[direction]["bw_bytes"] for j in jobs)
        blocks = [b for b in (lat_block(j, direction) for j in jobs) if b]
        mins = [b[0] for b in blocks if b[0] is not None]
        maxs = [b[2] for b in blocks if b[2] is not None]
        if not blocks or not mins or not maxs:
            return None
        div = blocks[0][4]
        if iops > 0:
            lat_avg = sum((b[1] or 0) * j[direction]["iops"]
                          for b, j in zip(blocks, jobs)) / iops
        else:
            lat_avg = sum(b[1] or 0 for b in blocks) / len(blocks)
        pcts = [b[3] for b in blocks if b[3] is not None]
        # group_reporting normally yields one merged entry; with per-job
        # entries instead, max() of percentiles is an upper bound
        p9999 = max(pcts) / div if pcts else None
        return {
            "iops": iops,
            "bw_mbs": bw / 1e6,
            "lat_min": min(mins) / div,
            "lat_avg": lat_avg / div,
            "lat_max": max(maxs) / div,
            "lat_p9999": p9999,
        }
    except Exception:
        return None


res_single = {}
res_multi = {}
bad = []
for path in sorted(glob.glob(os.path.join(JSON_DIR, "*.json"))):
    base = os.path.basename(path)
    m = SINGLE_RE.match(base)
    if m:
        pattern, bs, nj, qd = m.group(1), m.group(2), int(m.group(3)), int(m.group(4))
        mm = metrics(path, pattern)
        if mm:
            res_single[(pattern, bs, nj, qd)] = mm
        else:
            bad.append(base)
        continue
    m = MULTI_RE.match(base)
    if m:
        pattern, bs, nj, qd, tag = m.groups()
        mm = metrics(path, pattern)
        if mm:
            res_multi[(pattern, bs, int(nj), int(qd), tag)] = mm
        else:
            bad.append(base)

P_ORD = {p: i for i, (p, _) in enumerate(PATTERNS)}
B_ORD = {b: i for i, b in enumerate(BS_LIST)}


def lat_cols(m):
    return [round(m["lat_avg"], 3), round(m["lat_min"], 3), round(m["lat_max"], 3),
            round(m["lat_p9999"], 3) if m["lat_p9999"] is not None else ""]


with open(os.path.join(RESULT_DIR, "summary_single.csv"), "w", newline="",
          encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["pattern", "bs", "numjobs", "iodepth", "iops", "bw_MB/s",
                "lat_avg_ms", "lat_min_ms", "lat_max_ms", "lat_99.99th_ms"])
    for (p, bs, nj, qd), m in sorted(res_single.items(),
                                     key=lambda kv: (P_ORD[kv[0][0]], B_ORD[kv[0][1]],
                                                     kv[0][2], kv[0][3])):
        w.writerow([p, bs, nj, qd, round(m["iops"], 1), round(m["bw_mbs"], 2)] + lat_cols(m))

multi_tags = []
for d in MULTI_DISKS:
    t = os.path.basename(d)
    if t not in multi_tags:
        multi_tags.append(t)
with open(os.path.join(RESULT_DIR, "summary_multi.csv"), "w", newline="",
          encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["pattern", "bs", "numjobs", "iodepth", "disk", "iops", "bw_MB/s",
                "lat_avg_ms", "lat_min_ms", "lat_max_ms", "lat_99.99th_ms"])
    for p, _ in PATTERNS:
        for bs, nj, qd in MULTI[p]:
            for t in multi_tags:
                m = res_multi.get((p, bs, nj, qd, t))
                if not m:
                    continue
                w.writerow([p, bs, nj, qd, t, round(m["iops"], 1), round(m["bw_mbs"], 2)]
                           + lat_cols(m))

# expected-vs-found evidence for the run gate
missing = []
for p, _ in PATTERNS:
    if RUN_SINGLE:
        for bs in BS_LIST:
            for nj in NJ_LIST:
                for qd in QD_LIST:
                    if (p, bs, nj, qd) not in res_single:
                        missing.append("single %s bs=%s nj=%d qd=%d" % (p, bs, nj, qd))
    for bs, nj, qd in MULTI[p]:
        for t in multi_tags:
            if (p, bs, nj, qd, t) not in res_multi:
                missing.append("multi %s %s-%d-%d disk=%s" % (p, bs, nj, qd, t))
with open(os.path.join(RESULT_DIR, "missing_points.txt"), "w", encoding="utf-8") as f:
    if missing:
        f.write("\n".join(missing) + "\n")
print("single points found: %d / %d" % (len(res_single), 8 * 4 * 9 * 4 if RUN_SINGLE else 0))
print("multi points found: %d / %d"
      % (len(res_multi), sum(len(v) for v in MULTI.values()) * max(len(multi_tags), 1)))
print("bad json files: %d" % len(bad))
print("missing points: %d (see missing_points.txt)" % len(missing))


def build_xlsx(info):
    try:
        from openpyxl import Workbook
        from openpyxl.styles import Font
        from openpyxl.utils import get_column_letter
    except ImportError:
        print("openpyxl not available -> xlsx skipped (CSV summaries are written)")
        return
    wb = Workbook()
    bold = Font(bold=True)

    ws = wb.active
    ws.title = "单盘测试数据"
    ws.column_dimensions["A"].width = 24
    row = 2
    for p, label in PATTERNS:
        hdr = ["bs"] + ["%d_%d" % (nj, qd) for nj in NJ_LIST for qd in QD_LIST]
        ws.cell(row=row, column=1, value="%s IOPS" % label).font = bold
        row += 1
        for c, v in enumerate(hdr, 1):
            ws.cell(row=row, column=c, value=v).font = bold
        row += 1
        for bs in BS_LIST:
            ws.cell(row=row, column=1, value=bs)
            c = 2
            for nj in NJ_LIST:
                for qd in QD_LIST:
                    m = res_single.get((p, bs, nj, qd))
                    if m:
                        ws.cell(row=row, column=c, value=round(m["iops"], 1))
                    c += 1
            row += 1
        ws.cell(row=row, column=1,
                value="%s latency ms (min/avg/max/99.99th)" % label).font = bold
        row += 1
        for c, v in enumerate(hdr, 1):
            ws.cell(row=row, column=c, value=v).font = bold
        row += 1
        for bs in BS_LIST:
            for kind, key in (("min", "lat_min"), ("avg", "lat_avg"),
                              ("max", "lat_max"), ("99.99th", "lat_p9999")):
                ws.cell(row=row, column=1, value="%s_%s_lat" % (bs, kind))
                c = 2
                for nj in NJ_LIST:
                    for qd in QD_LIST:
                        m = res_single.get((p, bs, nj, qd))
                        if m and m[key] is not None:
                            ws.cell(row=row, column=c, value=round(m[key], 3))
                        c += 1
                row += 1
        row += 1
    for col in range(2, 2 + 36):
        ws.column_dimensions[get_column_letter(col)].width = 9

    ws2 = wb.create_sheet("单盘-多盘测试数据")
    ws2.column_dimensions["A"].width = 32
    row = 1
    for p, label in PATTERNS:
        combos = MULTI[p]
        ws2.cell(row=row, column=1,
                 value="%s (iops / 带宽MB/s / 平均时延ms)" % label).font = bold
        row += 1
        ws2.cell(row=row, column=1, value="disk").font = bold
        c = 2
        for bs, nj, qd in combos:
            ws2.cell(row=row, column=c, value="%s-%d-%d" % (bs, nj, qd)).font = bold
            for k, v in enumerate(("iops", "带宽", "平均时延")):
                ws2.cell(row=row + 1, column=c + k, value=v).font = bold
            c += 3
        row += 2
        if SINGLE_DEV:
            ws2.cell(row=row, column=1,
                     value=("SINGLE %s %s" % (SINGLE_DEV, info.get(SINGLE_DEV, ""))).strip())
            c = 2
            for bs, nj, qd in combos:
                m = res_single.get((p, bs, nj, qd))
                if m:
                    ws2.cell(row=row, column=c, value=round(m["iops"], 1))
                    ws2.cell(row=row, column=c + 1, value=round(m["bw_mbs"], 2))
                    ws2.cell(row=row, column=c + 2, value=round(m["lat_avg"], 3))
                c += 3
            row += 1
        for i, dev in enumerate(MULTI_DISKS, 1):
            tag = os.path.basename(dev)
            ws2.cell(row=row, column=1,
                     value="HDD%d %s %s" % (i, dev, info.get(dev, "")))
            c = 2
            for bs, nj, qd in combos:
                m = res_multi.get((p, bs, nj, qd, tag))
                if m:
                    ws2.cell(row=row, column=c, value=round(m["iops"], 1))
                    ws2.cell(row=row, column=c + 1, value=round(m["bw_mbs"], 2))
                    ws2.cell(row=row, column=c + 2, value=round(m["lat_avg"], 3))
                c += 3
            row += 1
        row += 1
    for col in range(2, 2 + 3 * max(len(MULTI[p]) for p, _ in PATTERNS)):
        ws2.column_dimensions[get_column_letter(col)].width = 10
    out = os.path.join(RESULT_DIR, "HDD_test_report.xlsx")
    wb.save(out)
    print("xlsx written: %s" % out)


info = disk_info()
build_xlsx(info)
if bad:
    with open(os.path.join(RESULT_DIR, "bad_json_files.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(bad) + "\n")
PYCOLLECT
    PYTHONIOENCODING=utf-8 python3 "$rdir/tools/collect.py" "$rdir" "$SINGLE_DISK" \
        "$(IFS=,; echo "${MULTI_DISKS[*]:-}")" 2>&1 | tee -a "$LOGS/report.log"
}

# --- main -------------------------------------------------------------------
if [[ -n "$REPORT_ONLY" ]]; then
    [[ -d "$REPORT_ONLY" ]] || { echo "no such dir: $REPORT_ONLY"; exit 1; }
    LOGS="$REPORT_ONLY/logs"; RUNLOG="$LOGS/run.log"; mkdir -p "$LOGS"
    log "=== report-only regeneration for $REPORT_ONLY"
    run_collector "$REPORT_ONLY"
    exit $?
fi

if [[ $ACK_DESTRUCTIVE -ne 1 ]]; then
    die "write tests destroy all data on the target disks; edit conf: ACK_DESTRUCTIVE=1"
fi
if [[ $SSD_PRECONDITION -eq 1 ]]; then
    [[ $RUN_SINGLE -eq 0 && $RUN_MULTI -eq 1 ]] || die "SSD_PRECONDITION requires multi-only mode"
    [[ "$SSD_RANDOM_PRECONDITION" == loops || "$SSD_RANDOM_PRECONDITION" == time ]] \
        || die "SSD_RANDOM_PRECONDITION must be loops (2 passes) or time (21600 seconds)"
    [[ "${PATTERNS[*]}" == "seqread seqwrite randread randwrite" ]] \
        || die "SSD preparation requires all four patterns in the standard order"
fi
if [[ $RUN_MULTI -eq 1 ]]; then
    [[ ${#MULTI_DISKS[@]} -ge 1 && -n "${MULTI_DISKS[0]:-}" ]] \
        || die "RUN_MULTI=1 but MULTI_DISKS is not set in conf"
fi
if [[ $RUN_SINGLE -eq 1 ]]; then
    [[ -n "$SINGLE_DISK" ]] || die "RUN_SINGLE=1 but SINGLE_DISK is not set in conf"
fi

if [[ -n "$RESUME_DIR" ]]; then
    RESULT_DIR="$RESUME_DIR"
else
    RESULT_DIR="$SCRIPT_DIR/hdd_fio_$(date +%Y%m%d_%H%M%S)"
fi
JSON_DIR="$RESULT_DIR/json"
JOBF_DIR="$RESULT_DIR/jobfile"
LOGS="$RESULT_DIR/logs"
mkdir -p "$JSON_DIR" "$JOBF_DIR" "$LOGS" "$RESULT_DIR/tools"
RUNLOG="$LOGS/run.log"

{
    echo "single_dev|$SINGLE_DISK"
    echo "multi_disks|$(IFS=,; echo "${MULTI_DISKS[*]}")"
    echo "run_single|$RUN_SINGLE"
    echo "multi_seqread|${MULTI_SEQREAD[*]}"
    echo "multi_seqwrite|${MULTI_SEQWRITE[*]}"
    echo "multi_randread|${MULTI_RANDREAD[*]}"
    echo "multi_randwrite|${MULTI_RANDWRITE[*]}"
} > "$RESULT_DIR/meta.txt"

log "=== HDD fio test start, result dir: $RESULT_DIR"
log "conf=$CONF single=$SINGLE_DISK multi=(${MULTI_DISKS[*]}) ramp=${RAMP_TIME}s runtime=${RUNTIME}s engine=$ENGINE offset_increment=${OFFSET_INCREMENT:-none}"

USED_DISKS=()
in_used() {
    local x
    for x in "${USED_DISKS[@]:-}"; do
        [[ "$x" == "$1" ]] && return 0
    done
    return 1
}
[[ $RUN_SINGLE -eq 1 ]] && USED_DISKS+=("$SINGLE_DISK")
if [[ $RUN_MULTI -eq 1 ]]; then
    for d in "${MULTI_DISKS[@]}"; do
        in_used "$d" || USED_DISKS+=("$d")
    done
fi

preflight

if [[ $RUN_SINGLE -eq 1 ]]; then
    pts=$(( 4 * ${#BS_LIST[@]} * ${#NJ_LIST[@]} * ${#QD_LIST[@]} ))
    log "ETA single phase: $pts points x $((RAMP_TIME + RUNTIME))s ~= $(( pts * (RAMP_TIME + RUNTIME) / 3600 )) hours"
fi
if [[ $RUN_MULTI -eq 1 ]]; then
    mpts=$(( ${#MULTI_SEQREAD[@]} + ${#MULTI_SEQWRITE[@]} + ${#MULTI_RANDREAD[@]} + ${#MULTI_RANDWRITE[@]} ))
    log "ETA multi phase: $mpts rounds x $((RAMP_TIME + RUNTIME))s (disks in parallel) ~= $(( mpts * (RAMP_TIME + RUNTIME) / 3600 )) hours"
fi

disable_caches "${USED_DISKS[@]}"

[[ $RUN_SINGLE -eq 1 ]] && run_single
if [[ $RUN_MULTI -eq 1 ]]; then
    if [[ $SSD_PRECONDITION -eq 1 ]]; then
        run_ssd_multi || die "SSD preparation/performance failed; later phases were not started"
    else
        run_multi
    fi
fi

restore_caches
CACHE_DIRTY=0

run_collector "$RESULT_DIR"

log "=== test done: OK=$OK_COUNT SKIP=$SKIP_COUNT FAIL=$FAIL_COUNT"
[[ -f "$LOGS/failed_points.txt" ]] && log "failed points: $LOGS/failed_points.txt"
log "summaries: $RESULT_DIR/summary_single.csv summary_multi.csv report: $RESULT_DIR/HDD_test_report.xlsx"
