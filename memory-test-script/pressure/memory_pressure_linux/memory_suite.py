#!/usr/bin/env python3
"""Run one Linux memory pressure case and collect its evidence."""
import argparse
import ast
from contextlib import contextmanager
import datetime as dt
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parent
CASES = ('memtester', 'eccmem', 'stressapptest')
HW_ERROR = re.compile(r'hardware error|machine check|\bmce:\s.*error|\b(?:un)?correct(?:ed|able)\s+(?:ECC\s+)?error|ECC\s+error|memory\s+error|kernel panic|Oops:|BUG:|out of memory|oom-kill|killed process|segfault|general protection', re.I)
TOOL_ERROR = re.compile(r'FAILURE|Traceback \(most recent call last\)|\bERROR\b|Status:\s*FAIL|\b(?:mlock|allocation)\s+(?:failed|error)|User exiting early', re.I)
ANSI_ESCAPE = re.compile(r'\x1b\[[0-?]*[ -/]*[@-~]')


def save_json(path, obj):
    path.write_text(json.dumps(obj, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')


def capture(argv, output=None, cwd=None):
    started = dt.datetime.now().astimezone().isoformat()
    try:
        proc = subprocess.run(argv, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              universal_newlines=True, errors='replace', timeout=45)
        rc, text = proc.returncode, proc.stdout
    except subprocess.TimeoutExpired as exc:
        partial = exc.stdout or b''
        if isinstance(partial, bytes):
            partial = partial.decode('utf-8', errors='replace')
        rc, text = 125, partial + '\n[COLLECTION TIMEOUT] ' + str(exc)
    except OSError as exc:
        rc, text = 125, str(exc)
    if output:
        output.write_text(text, encoding='utf-8')
        save_json(output.with_suffix(output.suffix + '.meta.json'),
                  {'command': argv, 'start': started, 'end': dt.datetime.now().astimezone().isoformat(), 'exit_code': rc})
    return rc, text


def cpu_list(text):
    cpus = set()
    for part in text.strip().split(','):
        ends = [int(x) for x in part.split('-')]
        if len(ends) == 1:
            cpus.add(ends[0])
        elif len(ends) == 2 and ends[0] <= ends[1]:
            cpus.update(range(ends[0], ends[1] + 1))
        else:
            raise ValueError('Invalid online CPU list')
    return cpus


def topology(text, online_ids=None):
    rows = [x.split(',') for x in text.splitlines() if x and not x.startswith('#')]
    online = [r for r in rows if (len(r) == 4 and r[3].strip().lower() in ('y', 'yes', '1'))
              or (len(r) == 3 and online_ids is not None and int(r[0]) in online_ids)]
    if not online or any(not r[1].isdigit() or not r[2].isdigit() for r in online):
        raise ValueError('Cannot identify online physical cores and sockets')
    return {'physical_cores': len({(r[2], r[1]) for r in online}),
            'logical_cpus': len(online), 'cpu_ids': [int(r[0]) for r in online]}


def occupied_tests(text, own_pid):
    busy = []
    for line in text.splitlines()[1:]:
        fields = line.strip().split(None, 2)
        if len(fields) < 3 or fields[0] == str(own_pid):
            continue
        comm, args = fields[1:]
        # Suite instances are serialized by flock. Do not match the ancestor
        # pane shell that can contain this runner's command line on older shells.
        if comm in ('fio', 'memtester', 'stressapptest', 'netperf', 'stress-ng', 'stress', 'mlc') or (
                comm in ('bash', 'sh', 'python', 'python3') and re.search(r'ctyun_cycle_launch|run\.py|spdk.*(?:test|stress)', args)):
            busy.append(line)
    return busy


def install_interrupt_handlers():
    signals = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGQUIT)

    def handler(signum, frame):
        # Repeated terminal/session signals must not interrupt cleanup itself.
        for sig in signals:
            signal.signal(sig, signal.SIG_IGN)
        raise KeyboardInterrupt('Interrupted by signal %d' % signum)

    for sig in signals:
        signal.signal(sig, handler)


@contextmanager
def cleanup_scope():
    """Finish owned-process cleanup before honoring another terminal signal."""
    if sys.platform != 'linux':
        yield
        return
    signals = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGQUIT)
    previous = {sig: signal.getsignal(sig) for sig in signals}
    pending = []
    for sig in signals:
        signal.signal(sig, lambda signum, frame: pending.append(signum))
    try:
        yield
    finally:
        for sig, handler in previous.items():
            signal.signal(sig, handler)
    if pending:
        raise KeyboardInterrupt('Interrupted during owned-process cleanup')


def meminfo():
    return {k: int(v.split()[0]) // 1024 for k, v in
            (line.split(':', 1) for line in Path('/proc/meminfo').read_text().splitlines())}


def allocation_mb(case, mode, total, available, cores):
    """Small smoke allocations exercise all workers; formal allocations stay full size."""
    if case == 'memtester':
        per_worker = min(int(total * .94), available - 1024) // cores
        if mode == 'smoke':
            per_worker = min(per_worker, 64)
        if per_worker < 64 or (mode != 'smoke' and per_worker * cores < total * .90):
            raise RuntimeError('Insufficient available memory for the requested memtester mode')
        return per_worker
    mb = int(total * .94)
    if mode == 'smoke':
        mb = min(mb, 8192)
    if mb > available - 256:
        raise RuntimeError('Insufficient available memory for the requested stressapptest mode')
    return mb


def sat_startup_grace(memory_mb, cores):
    # Thread startup and buffer initialization can both contribute to the delay.
    return max(60, cores + math.ceil(memory_mb / 8192))


def sat_steady_samples(samples, log, seconds):
    """Use the measured vendor countdown, including only complete CPU sample windows."""
    tick = re.search(r'^(\d{4}/\d\d/\d\d-\d\d:\d\d:\d\d)\([^)]*\)\s+Log: Seconds remaining: (\d+)', log, re.M)
    if not tick or not 0 < int(tick[2]) < seconds:
        return []
    observed = dt.datetime.strptime(tick[1], '%Y/%m/%d-%H:%M:%S').timestamp()
    start = observed - (seconds - int(tick[2]))
    return [row for row in samples if row['cpu_window_started_epoch'] >= start + 1
            and row['sampled_at_epoch'] <= start + seconds - 1]


def read_cpu():
    values = [int(x) for x in Path('/proc/stat').read_text().splitlines()[0].split()[1:9]]
    return sum(values), values[3] + values[4]


def proc_table():
    rows = {}
    for p in Path('/proc').glob('[0-9]*/stat'):
        try:
            text = p.read_text()
            tail = text[text.rfind(')') + 2:].split()
            rows[int(p.parent.name)] = {'name': text[text.find('(') + 1:text.rfind(')')],
                                        'state': tail[0], 'ppid': int(tail[1]), 'pgid': int(tail[2])}
        except (OSError, ValueError, IndexError):
            continue
    return rows


def owned_processes(groups):
    return {pid: row for pid, row in proc_table().items()
            if row['pgid'] in groups and row['state'] != 'Z'}


def stop_groups(groups):
    """Only stop sessions created by this wrapper, never processes by name."""
    for sig, wait in ((signal.SIGTERM, 3), (signal.SIGKILL, 2)):
        for pgid in groups:
            try:
                os.killpg(pgid, sig)
            except ProcessLookupError:
                pass
        deadline = time.monotonic() + wait
        while time.monotonic() < deadline and owned_processes(groups):
            time.sleep(.1)
        if not owned_processes(groups):
            return
    if owned_processes(groups):
        raise RuntimeError('Owned test processes remain after cleanup')


def check_memtester(results, expected):
    return len(results) == expected and all(r['timed_out'] and r['elapsed_seconds'] >= r['requested_seconds'] for r in results)


def sel_delta(before, after):
    old = {s.strip() for s in before.splitlines() if s.strip()}
    return [s for s in after.splitlines() if s.strip() and s.strip() not in old]


def eccmem_evidence(text):
    """Count vendor scan work evidence without treating its exit code as success."""
    text = ANSI_ESCAPE.sub('', text)
    rounds, current = [], None
    errors = []
    for line in text.splitlines():
        if re.search(r'/dev/kkmmap.*not exist', line, re.I) or TOOL_ERROR.search(line):
            errors.append(line)
        if 'start run memscan' in line:
            current = {'planned_chunks': None, 'started_chunks': 0, 'read_chunks': 0,
                       'stopped': False, 'no_ue_marker': False}
            rounds.append(current)
        if current is None:
            continue
        match = re.search(r'\brun_cmd_list\s*:\s*(\[.*\])', line)
        if match:
            try:
                commands = ast.literal_eval(match.group(1))
                if not isinstance(commands, list) or not all(isinstance(x, str) for x in commands):
                    raise ValueError('Invalid command list')
                current['planned_chunks'] = len(commands)
            except (ValueError, SyntaxError):
                errors.append('Cannot parse vendor scan command list: ' + line)
        if re.search(r'\bexcute\s+.+\s+start\b', line):
            current['started_chunks'] += 1
        if re.search(r'(?:^|[\s:])scan_read\s*$', line):
            current['read_chunks'] += 1
        if 'stop run memscan' in line:
            current['stopped'] = True
        if 'not find UE' in line:
            current['no_ue_marker'] = True
    for row in rounds:
        row['read_work_complete'] = (row['planned_chunks'] is not None and row['planned_chunks'] > 0
                                    and row['planned_chunks'] == row['started_chunks'] == row['read_chunks']
                                    and row['stopped'] and row['no_ue_marker'])
    return {'memtester_started': 'start run memtester' in text,
            'memtester_stage_returned': 'stop run memtester' in text,
            'scan_rounds': rounds, 'completed_scan_rounds': sum(r['read_work_complete'] for r in rounds),
            'error_lines': errors, 'memtester_success_stdout_available': False,
            'ce_ue_verdict_source': 'EXTERNAL_OS_AND_BMC_LOGS_REQUIRED'}


def ipmi_command():
    command = ['ipmitool']
    host = os.environ.get('BMC_HOST')
    if host:
        if not os.environ.get('BMC_USER') or not os.environ.get('IPMI_PASSWORD'):
            raise ValueError('Remote BMC requires BMC_USER and IPMI_PASSWORD environment variables')
        command += ['-I', 'lanplus', '-H', host, '-U', os.environ['BMC_USER'], '-E']
    return command + ['sel', 'elist']


def collect_logs(folder, ipmi, since=None):
    folder.mkdir()
    status = {}
    status['dmesg'], _ = capture(['dmesg'], folder / 'dmesg.txt')
    status['sel'], _ = capture(ipmi, folder / 'sel.txt')
    for name in ('messages', 'syslog', 'kern.log'):
        src = Path('/var/log') / name
        if src.exists():
            try:
                shutil.copyfile(src, folder / name)
                status[name] = 0
            except OSError as exc:
                status[name] = str(exc)
    args = ['journalctl', '--no-pager', '-o', 'short-iso']
    # Do not read an unbounded historical journal before a multi-hour test.
    journal_since = since or (dt.datetime.now() - dt.timedelta(minutes=5)).strftime('%Y-%m-%d %H:%M:%S')
    args += ['--since', journal_since]
    status['journal'], _ = capture(args, folder / 'journal.txt')
    save_json(folder / 'collection.json', status)
    return status


def tool_paths():
    bundled_mt = ROOT / 'tools/eccmem/memscan/memtester'
    built_sat = ROOT / 'build/stressapptest-1.0.11/src/stressapptest'
    fallback_mt = str(bundled_mt) if os.uname().machine == 'x86_64' else None
    return {'memtester': os.environ.get('MEMTESTER_BIN') or shutil.which('memtester') or fallback_mt,
            'stressapptest': os.environ.get('SAT_BIN') or (str(built_sat) if built_sat.is_file() else shutil.which('stressapptest')),
            'eccmem': str(ROOT / 'tools/eccmem/run.py')}


def preflight(config, case, folder):
    errors, notes = [], []
    manifest = json.loads((ROOT / 'vendor_integrity.json').read_text())
    for entry in manifest:
        source = ROOT / entry['path']
        if not source.is_file() or hashlib.sha256(source.read_bytes()).hexdigest() != entry['sha256']:
            errors.append('Vendor tool integrity mismatch: ' + entry['path'])
    rc, serial = capture(['dmidecode', '-s', 'system-serial-number'], folder / 'serial.txt')
    if rc or serial.strip() != config['expected_serial']:
        errors.append('System serial does not match expected_serial')
    rc, dimms = capture(['dmidecode', '-t', '17'], folder / 'dimms.txt')
    parts = []
    for block in re.split(r'^Memory Device[ \t]*$', dimms, flags=re.M)[1:]:
        size = re.search(r'^[ \t]*Size:[ \t]*([^\r\n]*)', block, re.M)
        if size and re.fullmatch(r'No Module Installed|Not Installed|0\s*(?:[KMGTP]?B)?',
                                 size.group(1).strip(), re.I):
            continue
        m = re.search(r'^[ \t]*Part Number:[ \t]*([^\r\n]*)', block, re.M)
        parts.append(m.group(1).strip() if m else None)
    if rc or not parts or any(p != config['expected_memory_part'] for p in parts):
        errors.append('Installed DIMM part numbers do not all match expected_memory_part')
    expected_count = config.get('expected_dimm_count')
    if expected_count is not None and len(parts) != expected_count:
        errors.append('Installed DIMM count does not match expected_dimm_count')
    rc, text = capture(['lscpu', '-p=CPU,CORE,SOCKET,ONLINE'], folder / 'cpu_topology.txt')
    if rc:
        rc, text = capture(['lscpu', '-p=CPU,CORE,SOCKET'], folder / 'cpu_topology_legacy.txt')
        if rc:
            raise ValueError('lscpu cannot read physical core topology')
        online = Path('/sys/devices/system/cpu/online').read_text()
        (folder / 'online_cpus.txt').write_text(online, encoding='utf-8')
        topo = topology(text, cpu_list(online))
    else:
        topo = topology(text)
    if set(os.sched_getaffinity(0)) != set(topo['cpu_ids']):
        errors.append('CPU affinity restricts the suite; full-system CPU measurements would be invalid')
    rc, ps = capture(['ps', '-eo', 'pid,comm,args'])
    # Inspect arguments for occupancy but never save other processes' arguments.
    safe_processes = ['PID COMMAND']
    safe_processes.extend(' '.join(line.split(None, 2)[:2]) for line in ps.splitlines()[1:])
    (folder / 'processes.txt').write_text('\n'.join(safe_processes) + '\n', encoding='utf-8')
    busy = [' '.join(line.split(None, 2)[:2]) for line in occupied_tests(ps, os.getpid())]
    if rc or busy:
        errors.append('Occupied host: ' + '; '.join(busy))
    tools = tool_paths()
    cases = CASES if case == 'all' else (case,)
    for name in cases:
        path = tools[name]
        if not path or not Path(path).is_file():
            errors.append('Missing tool: ' + name)
        elif name in ('memtester', 'stressapptest') and not os.access(path, os.X_OK):
            errors.append('Tool is not executable: ' + name)
    versions = {}
    if 'memtester' in cases and tools['memtester'] and Path(tools['memtester']).is_file():
        binary = Path(tools['memtester']).read_bytes()
        match = re.search(rb'memtester version ([0-9]+\.[0-9]+\.[0-9]+)', binary)
        versions['memtester'] = {'method': 'BINARY_STRING_NOT_EXECUTED',
                                 'version': match.group(1).decode() if match else None,
                                 'sha256': hashlib.sha256(binary).hexdigest()}
        if not match or tuple(map(int, match.group(1).decode().split('.'))) < (4, 3, 0):
            errors.append('Cannot confirm memtester version >=4.3.0 from the selected binary')
    if 'stressapptest' in cases and tools['stressapptest'] and Path(tools['stressapptest']).is_file():
        # Upstream 1.0.11 exits directly after printing version/help for -h.
        rc, help_text = capture([tools['stressapptest'], '-h'], folder / 'stressapptest_version.txt')
        match = re.search(r'SAT revision\s+([^,\s]+)', help_text)
        versions['stressapptest'] = {'method': 'HELP_OUTPUT', 'version': match.group(1) if match else None,
                                     'sha256': hashlib.sha256(Path(tools['stressapptest']).read_bytes()).hexdigest()}
        if rc or not match or not re.match(r'^1\.0\.11(?:_|$)', match.group(1)):
            errors.append('Selected stressapptest is not the case-required 1.0.11; build the bundled official source')
    save_json(folder / 'tool_versions.json', versions)
    if 'eccmem' in cases:
        if os.uname().machine != 'x86_64':
            errors.append('The supplied eccmem vendor payload requires x86_64')
        if ' ' in str(ROOT):
            errors.append('The eccmem vendor launcher requires a test workspace path without spaces')
        if topo['physical_cores'] % 2:
            errors.append('Odd physical core count: half-core eccmem process count is not an integer')
        rc, text = capture([sys.executable, '-c', 'import psutil; from oslo_concurrency import processutils'], folder / 'eccmem_dependencies.txt')
        if rc:
            errors.append('Missing eccmem Python dependencies; see eccmem_dependencies.txt')
        if not Path('/dev/kkmmap').is_char_device():
            errors.append('Missing /dev/kkmmap; build/load kkmmap for the running kernel per vendor readme')
        if not Path('/sys/module/kkmmap').is_dir():
            errors.append('kkmmap is not loaded; verify/build/load it for the running kernel before starting vendor code')
        if not os.access(ROOT / 'tools/eccmem/memscan/memtester', os.X_OK):
            errors.append('Vendor eccmem memtester is not executable')
    for cmd in ('ipmitool',):
        if not shutil.which(cmd):
            errors.append('Missing log collection command: ' + cmd)
    try:
        ipmi = ipmi_command()
        rc, _ = capture(ipmi, folder / 'bmc_probe.txt')
        if rc:
            errors.append('BMC SEL read failed')
    except ValueError as exc:
        errors.append(str(exc))
    if capture(['dmesg'], folder / 'dmesg_probe.txt')[0]:
        errors.append('dmesg read failed')
    capture(['uname', '-r'], folder / 'running_kernel.txt')
    save_json(folder / 'preflight.json', {'errors': errors, 'notes': notes, 'topology': topo,
                                         'installed_dimm_count': len(parts), 'tools': tools,
                                         'overcommit_memory': Path('/proc/sys/vm/overcommit_memory').read_text().strip()})
    return errors, notes, topo, tools


def run_commands(commands, cwd, seconds, case, folder, expected_workers, required_seconds=None):
    """Supervise independent owned sessions against an actual monotonic deadline."""
    children, handles, results, samples = [], [], [], []
    required_seconds = seconds if required_seconds is None else required_seconds
    try:
        for i, argv in enumerate(commands, 1):
            out = folder / ('tool_%02d.log' % i)
            handle = out.open('w', encoding='utf-8')
            handles.append(handle)
            start = time.monotonic()
            child = subprocess.Popen(argv, cwd=cwd, stdout=handle, stderr=subprocess.STDOUT,
                                     start_new_session=True)
            children.append((child, start, argv, out))
        deadline = max(t for _, t, _, _ in children) + seconds
        previous = read_cpu()
        previous_sample_epoch = time.time()
        next_sample = time.monotonic() + 2
        while True:
            now = time.monotonic()
            alive = [p for p, _, _, _ in children if p.poll() is None]
            if not alive or now >= deadline:
                break
            if len(alive) != len(children):
                raise RuntimeError('A test worker exited before the full test interval')
            if now >= next_sample:
                current = read_cpu()
                sample_epoch = time.time()
                delta = current[0] - previous[0]
                cpu = 100 * (1 - (current[1] - previous[1]) / delta) if delta else 0
                previous = current
                mem = meminfo()
                processes = owned_processes({p.pid for p, _, _, _ in children})
                count = sum(r['name'] == 'memtester' for r in processes.values())
                row = {'elapsed': now - children[0][1], 'cpu_pct': round(cpu, 2),
                       'memory_pct': round(100 * (1 - mem['MemAvailable'] / mem['MemTotal']), 2),
                       'owned_memtester_processes': count, 'sampled_at_epoch': sample_epoch,
                       'cpu_window_started_epoch': previous_sample_epoch}
                previous_sample_epoch = sample_epoch
                samples.append(row)
                with (folder / 'usage.jsonl').open('a', encoding='utf-8') as log:
                    log.write(json.dumps(row) + '\n')
                capture(['top', '-b', '-n', '1'], folder / ('top_%04d.txt' % len(samples)))
                next_sample = time.monotonic() + (5 if seconds <= 120 else 60)
                if case == 'eccmem' and any(TOOL_ERROR.search(p.read_text(encoding='utf-8', errors='replace')) for _, _, _, p in children):
                    raise RuntimeError('eccmem reported a tool error; no automatic restart')
            time.sleep(.2)
        for child, start, argv, out in children:
            timed_out = child.poll() is None
            elapsed = time.monotonic() - start
            results.append({'command': argv, 'log': out.name, 'requested_seconds': required_seconds,
                            'supervisor_deadline_seconds': seconds,
                            'elapsed_seconds': elapsed, 'timed_out': timed_out,
                            'exit_code_before_cleanup': child.poll()})
        if case in ('memtester', 'eccmem'):
            if case == 'memtester' and not check_memtester(results, expected_workers):
                raise RuntimeError('Not every memtester worker ran for the complete interval')
            if case == 'eccmem' and not all(r['timed_out'] for r in results):
                raise RuntimeError('eccmem parent exited before the complete interval')
        else:
            if any(r['timed_out'] or r['exit_code_before_cleanup'] != 0 for r in results):
                raise RuntimeError('Tool exited nonzero or exceeded the deadline')
            if case == 'stressapptest' and any(r['elapsed_seconds'] < required_seconds for r in results):
                raise RuntimeError('stressapptest exited before the requested test duration')
    finally:
        with cleanup_scope():
            if not results:
                results = [{'command': argv, 'log': out.name, 'requested_seconds': required_seconds,
                            'elapsed_seconds': time.monotonic() - start, 'timed_out': False,
                            'exit_code_before_cleanup': p.poll()} for p, start, argv, out in children]
            groups = {p.pid for p, _, _, _ in children}
            cleanup_errors = []
            try:
                stop_groups(groups)
            except Exception as exc:
                cleanup_errors.append(str(exc))
            for index, (p, _, _, _) in enumerate(children):
                try:
                    p.wait(timeout=1)
                except subprocess.TimeoutExpired:
                    cleanup_errors.append('Process not reaped: %d' % p.pid)
                results[index]['exit_code_after_cleanup'] = p.returncode
            for h in handles:
                h.close()
            save_json(folder / 'process_results.json', results)
            if cleanup_errors:
                save_json(folder / 'cleanup_errors.json', cleanup_errors)
                raise RuntimeError('Owned-process cleanup failed: ' + '; '.join(cleanup_errors))
    return samples


def analyze_logs(folder, before, after):
    issues = []
    if any(status.get(x) != 0 for status in (before, after) for x in ('dmesg', 'sel')):
        issues.append('Required system/BMC evidence collection failed')
    if after.get('journal') != 0 and after.get('messages') != 0 and after.get('syslog') != 0:
        issues.append('No usable journal/messages/syslog evidence')
    new_sel = sel_delta((folder / 'before/sel.txt').read_text(), (folder / 'after/sel.txt').read_text())
    removed_sel = sel_delta((folder / 'after/sel.txt').read_text(), (folder / 'before/sel.txt').read_text())
    (folder / 'sel_new_events.txt').write_text('\n'.join(new_sel) + '\n', encoding='utf-8')
    (folder / 'sel_missing_baseline_events.txt').write_text('\n'.join(removed_sel) + '\n', encoding='utf-8')
    if new_sel:
        issues.append('New or replaced BMC SEL records require review')
    if removed_sel:
        issues.append('Baseline BMC SEL records disappeared; test-window SEL continuity is uncertain')
    matches = []
    for p in (folder / 'after').iterdir():
        if p.suffix == '.json' or p.name == 'sel.txt':
            continue
        old = folder / 'before' / p.name
        text = p.read_text(encoding='utf-8', errors='replace')
        if old.exists():
            old_text = old.read_text(encoding='utf-8', errors='replace')
            if text.startswith(old_text):
                text = text[len(old_text):]
            elif p.name != 'journal.txt':
                # Ring buffer rollover/log rotation: keep full output and require review.
                issues.append('Log baseline changed or rotated: ' + p.name)
        matches.extend(p.name + ':' + line for line in text.splitlines() if HW_ERROR.search(line))
    for p in folder.glob('tool_*.log'):
        matches.extend(p.name + ':' + line for line in p.read_text(encoding='utf-8', errors='replace').splitlines() if TOOL_ERROR.search(line))
    live = folder / 'live_dmesg.log'
    if live.exists():
        text = live.read_text(encoding='utf-8', errors='replace')
        baseline = (folder / 'before/dmesg.txt').read_text(encoding='utf-8', errors='replace')
        if text.startswith(baseline):
            text = text[len(baseline):]
        else:
            issues.append('Live dmesg did not start with the saved baseline; review full capture')
        matches.extend('live_dmesg.log:' + line for line in text.splitlines() if HW_ERROR.search(line))
    (folder / 'error_candidates.txt').write_text('\n'.join(matches) + '\n', encoding='utf-8')
    if matches:
        issues.append('Hardware/tool error candidates found; review before any subsequent case')
    return issues


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('preflight', 'run'))
    parser.add_argument('--case', choices=('all',) + CASES, default='all')
    parser.add_argument('--config', type=Path, default=ROOT / 'target.json')
    parser.add_argument('--mode', choices=('smoke', 'formal', 'highfreq'), default='smoke')
    parser.add_argument('--bios-configured', action='store_true', help='Record that MCA=1, funnel=0 and CE small-storm=0 have actually been set')
    parser.add_argument('--memtester-cpu-basis', choices=('logical', 'physical'),
                        help='Memtester workers: online logical CPUs or physical cores')
    args = parser.parse_args()
    if sys.version_info < (3, 8):
        parser.error('Python 3.8 or later is required')
    if sys.platform != 'linux' or os.geteuid() != 0:
        parser.error('Run on the Linux test host as root')
    if args.action == 'run' and args.case == 'all':
        parser.error('Run one case at a time; inspect ECC evidence before continuing')
    if args.mode == 'highfreq' and args.case != 'stressapptest':
        parser.error('highfreq mode is only defined for stressapptest')
    if args.memtester_cpu_basis and args.case != 'memtester':
        parser.error('--memtester-cpu-basis requires --case memtester')
    os.environ['LC_ALL'] = 'C'
    try:
        config = json.loads(args.config.read_text(encoding='utf-8-sig'))
        if not isinstance(config, dict):
            raise ValueError('expected a JSON object')
        keys = ('expected_serial', 'expected_memory_part')
        if any(not isinstance(config.get(k), str) or not config[k].strip()
               or config[k].strip().startswith('REPLACE_') for k in keys):
            raise ValueError('set expected_serial and expected_memory_part from the test assignment')
        count = config.get('expected_dimm_count')
        if count is not None and (type(count) is not int or count < 1):
            raise ValueError('expected_dimm_count must be a positive integer')
        config = {k: config[k].strip() for k in keys}
        if count is not None:
            config['expected_dimm_count'] = count
    except (OSError, ValueError) as exc:
        parser.error('Cannot use %s: %s' % (args.config, exc))
    import fcntl
    # This serializes this suite; external occupancy is checked separately.
    lock = open('/run/lock/memory_suite.lock', 'w')
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        parser.error('Another memory suite process owns the host lock')
    stamp = dt.datetime.now().astimezone().strftime('%Y%m%d_%H%M%S_%f')
    folder = ROOT / 'results' / (stamp + '_' + args.action + '_' + args.case)
    folder.mkdir(parents=True, exist_ok=False)
    save_json(folder / 'invocation.json', {'command': [sys.executable] + sys.argv,
              'started_at': dt.datetime.now().astimezone().isoformat(), 'expected_target': config,
              'runner_sha256': hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
              'package_manifest_sha256': hashlib.sha256((ROOT / 'SHA256SUMS').read_bytes()).hexdigest() if (ROOT / 'SHA256SUMS').exists() else None})
    print('Evidence: ' + str(folder), flush=True)
    try:
        errors, notes, topo, tools = preflight(config, args.case, folder)
    except Exception as exc:
        save_json(folder / 'summary.json', {'state': 'BLOCKED', 'issues': [str(exc)]})
        print('BLOCKED: ' + str(exc), flush=True)
        return 2
    cores = topo['physical_cores']
    cpu_basis = args.memtester_cpu_basis or ('logical' if args.mode == 'formal' else 'physical')
    workers = topo['logical_cpus'] if args.case == 'memtester' and cpu_basis == 'logical' else cores
    if args.case == 'memtester':
        notes.append('Memtester worker plan: %d (%s CPU count)' % (workers, cpu_basis))
    if errors or args.action == 'preflight':
        state = 'BLOCKED' if errors else 'PREFLIGHT_COMPLETE'
        save_json(folder / 'summary.json', {'state': state, 'issues': errors, 'notes': notes})
        print(state + ': ' + '; '.join(errors + notes), flush=True)
        return 2 if errors else 0
    if args.mode != 'smoke' and not args.bios_configured:
        save_json(folder / 'summary.json', {'state': 'BLOCKED', 'issues': ['BIOS tightened profile is not recorded as configured']})
        print('BLOCKED: Set MCA=1, funnel=0, CE small-storm=0 and record --bios-configured')
        return 2
    seconds = 60 if args.mode == 'smoke' else (7200 if args.mode == 'highfreq' else 10800)
    ipmi = ipmi_command()
    since = dt.datetime.now().astimezone().strftime('%Y-%m-%d %H:%M:%S')
    before = collect_logs(folder / 'before', ipmi)
    if before.get('dmesg') or before.get('sel'):
        save_json(folder / 'summary.json', {'state': 'BLOCKED', 'issues': ['Baseline log collection failed']})
        return 2
    issues, samples = [], []
    interrupted = False
    memory_before = meminfo()
    start = time.monotonic()

    install_interrupt_handlers()
    kernel_watch, kernel_handle = None, None
    vendor_work = None
    try:
        kernel_handle = (folder / 'live_dmesg.log').open('w', encoding='utf-8')
        kernel_watch = subprocess.Popen(['dmesg', '-w'], stdout=kernel_handle,
                                        stderr=subprocess.STDOUT, start_new_session=True)
        cwd = str(ROOT)
        grace = 0
        if args.case == 'memtester':
            total, available = memory_before['MemTotal'], memory_before['MemAvailable']
            size = allocation_mb('memtester', args.mode, total, available, workers)
            commands = [[tools['memtester'], str(size) + 'M', '0'] for _ in range(workers)]
        elif args.case == 'eccmem':
            vendor_work = folder / 'tool_work'
            shutil.copytree(Path(tools['eccmem']).parent, vendor_work)
            binary = vendor_work / 'memscan/memtester'
            original = vendor_work / 'memscan/vendor_original'
            original.mkdir()
            binary.rename(original / 'memtester')
            shutil.copyfile(ROOT / 'eccmem_memtester_adapter.py', binary)
            binary.chmod(0o755)
            # Preserve scan_time=1 so both memtester and physical memscan stages run.
            cwd = str(vendor_work)
            commands = [[sys.executable, '-u', str(vendor_work / 'run.py'), '--p_num', str(cores // 2), '--always', 'True']]
        else:
            mb = allocation_mb('stressapptest', args.mode, memory_before['MemTotal'], memory_before['MemAvailable'], cores)
            commands = [[tools['stressapptest'], '-i', str(cores), '-C', str(cores), '-W', '-M', str(mb), '-s', str(seconds)]]
            # SAT's own timer needs a bounded startup/exit grace; elapsed is recorded.
            grace = sat_startup_grace(mb, cores)
        samples = run_commands(commands, cwd, seconds + grace, args.case, folder, workers, required_seconds=seconds)
        if args.case in ('memtester', 'stressapptest'):
            steady = [s for s in samples if s['elapsed'] >= min(30, seconds / 3)]
            if args.case == 'stressapptest' and args.mode != 'smoke':
                steady = sat_steady_samples(samples, (folder / 'tool_01.log').read_text(encoding='utf-8', errors='replace'), seconds)
                save_json(folder / 'timed_utilization.json', {'source': 'stressapptest countdown', 'samples': steady})
            if not steady:
                issues.append('No usable steady-state utilization samples')
            elif args.mode != 'smoke' and any(s['cpu_pct'] < 90 or s['memory_pct'] < 90 for s in steady):
                issues.append('Steady-state CPU or memory utilization below 90%')
            if args.case == 'memtester' and any(s['owned_memtester_processes'] != workers for s in steady):
                issues.append('Owned memtester process count does not equal the planned worker count')
        if args.case == 'eccmem':
            text = (folder / 'tool_01.log').read_text(encoding='utf-8', errors='replace')
            evidence = eccmem_evidence(text)
            save_json(folder / 'eccmem_evidence.json', evidence)
            if not evidence['memtester_started']:
                issues.append('No evidence that eccmem entered the memtester stage')
            if evidence['error_lines']:
                issues.append('eccmem contains error or missing-device evidence; parent liveness is not success')
            if (any(not r['read_work_complete'] for r in evidence['scan_rounds'][:-1]) or
                    any(r['stopped'] and not r['read_work_complete'] for r in evidence['scan_rounds'])):
                issues.append('eccmem finished a scan stage without matching planned/started/read chunk counts')
            if args.mode != 'smoke' and not evidence['completed_scan_rounds']:
                issues.append('No complete physical memscan round evidenced; full-chain coverage remains unproven')
            notes.append('Vendor memtester success stdout is discarded by the vendor tool; CE/UE judgment requires independent OS/BMC evidence')
            if (folder / 'eccmem_memtester_fixups.jsonl').exists():
                notes.append('Vendor sub-page remainder was rounded up to one actual tested page; see eccmem_memtester_fixups.jsonl')
        if args.case == 'stressapptest':
            text = (folder / 'tool_01.log').read_text(encoding='utf-8', errors='replace')
            if not re.search(r'Status:\s*PASS', text):
                issues.append('stressapptest completion PASS marker missing')
    except KeyboardInterrupt:
        interrupted = True
        issues.append('Interrupted: full test duration/round count not completed')
    except Exception as exc:
        issues.append(str(exc))
        interrupted = True
    finally:
        # No further workloads are launched; finish evidence and state restoration.
        for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGQUIT):
            signal.signal(sig, signal.SIG_IGN)
        if kernel_watch:
            if kernel_watch.poll() is not None:
                issues.append('Live dmesg collector exited during the test window')
            try:
                stop_groups({kernel_watch.pid})
                kernel_watch.wait()
            except Exception as exc:
                issues.append('Live dmesg collector cleanup failed: ' + str(exc))
        if kernel_handle:
            kernel_handle.close()
        if args.case == 'eccmem' and vendor_work:
            if (vendor_work / 'log').is_dir():
                try:
                    shutil.copytree(vendor_work / 'log', folder / 'vendor_logs', dirs_exist_ok=True)
                except OSError as exc:
                    issues.append('Vendor log copy failed: ' + str(exc))
            if not (folder / 'eccmem_evidence.json').exists() and (folder / 'tool_01.log').exists():
                save_json(folder / 'eccmem_evidence.json', eccmem_evidence((folder / 'tool_01.log').read_text(encoding='utf-8', errors='replace')))
        after = collect_logs(folder / 'after', ipmi, since)
        issues.extend(analyze_logs(folder, before, after))
        memory_after = meminfo()
        if args.case == 'stressapptest':
            save_json(folder / 'memory_release.json', {'before_mb': memory_before, 'after_mb': memory_after})
            if args.mode != 'smoke' and samples and memory_after['MemTotal'] - memory_after['MemAvailable'] >= max(s['memory_pct'] for s in samples) / 100 * memory_after['MemTotal'] * .7:
                issues.append('Memory usage did not fall sufficiently after stressapptest exit')
        state = 'INCOMPLETE' if interrupted else ('REVIEW_REQUIRED' if issues else 'EXECUTION_COMPLETE')
        save_json(folder / 'summary.json', {'state': state, 'case': args.case, 'mode': args.mode,
                  'completed_at': dt.datetime.now().astimezone().isoformat(),
                  'exit_code': 1 if issues else 0,
                  'requested_seconds': seconds,
                  'elapsed_seconds': time.monotonic() - start, 'physical_cores': cores,
                  'online_logical_cpus': topo['logical_cpus'],
                  'expected_memtester_workers': workers if args.case == 'memtester' else None,
                  'memtester_cpu_basis': cpu_basis if args.case == 'memtester' else None,
                  'bios_profile_recorded': args.bios_configured, 'issues': issues, 'notes': notes,
                  'formal_verdict': 'USER_REVIEW_REQUIRED', 'smoke_is_not_formal': args.mode == 'smoke'})
        print(state + ': ' + '; '.join(issues), flush=True)
    return 1 if issues else 0


if __name__ == '__main__':
    sys.exit(main())
