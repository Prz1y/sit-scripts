#!/usr/bin/env python3
"""Run all three formal pressure cases (00008.01, 00009.01, 00010.01) in order, stopping on evidence requiring review."""
import datetime as dt
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tarfile

from memory_suite import ROOT, save_json

CASES = (
    ('00008.01', 'memtester'),
    ('00009.01', 'eccmem'),
    ('00010.01', 'stressapptest'),
)
DURATION = 10800
ECC = re.compile(
    r'Hardware Error|memory failure|machine check (?:error|exception)|'
    r'(?:ECC|EDAC).*\b(?:CE|UE|correctable|uncorrectable)\b|'
    r'\b[CU]E (?:error|on DIMM)|(?:un)?correct(?:ed|able) (?:ECC |memory )?error',
    re.I,
)


def time_now():
    return dt.datetime.now().astimezone().isoformat(timespec='seconds')


def record(batch, state, **fields):
    row = {'time': time_now(), 'state': state, **fields}
    with (batch / 'events.jsonl').open('a', encoding='utf-8') as fp:
        fp.write(json.dumps(row, ensure_ascii=False) + '\n')
    print(json.dumps(row, ensure_ascii=False), flush=True)


def evidence_path(log, case):
    lines = log.read_text(encoding='utf-8', errors='replace').splitlines()
    result = next((Path(s[10:]).resolve(strict=True) for s in lines if s.startswith('Evidence: ')), None)
    if result is None or result.parent != ROOT / 'results' or not result.name.endswith('_run_' + case):
        raise RuntimeError('Case launcher did not produce its expected result directory')
    return result


def review_result(result, case, returncode):
    summary = json.loads((result / 'summary.json').read_text(encoding='utf-8'))
    if (
        returncode
        or summary.get('state') != 'EXECUTION_COMPLETE'
        or summary.get('case') != case
        or summary.get('mode') != 'formal'
        or summary.get('issues')
        or summary.get('requested_seconds') != DURATION
        or summary.get('elapsed_seconds', 0) < DURATION
    ):
        return ['Case needs review: ' + json.dumps(summary, ensure_ascii=False)]

    findings = []
    for name in ('dmesg.txt', 'messages'):
        before, after = result / 'before' / name, result / 'after' / name
        if not after.exists() and name == 'messages':
            continue
        old, new = before.read_text(errors='replace'), after.read_text(errors='replace')
        if not new.startswith(old):
            findings.append(f'{name} baseline continuity needs review')
        else:
            findings.extend(f'{name}: {line}' for line in new[len(old):].splitlines() if ECC.search(line))
    journal = result / 'after/journal.txt'
    if journal.exists():
        findings.extend('journal: ' + line for line in journal.read_text(errors='replace').splitlines() if ECC.search(line))
    for name in ('error_candidates.txt', 'sel_new_events.txt', 'sel_missing_baseline_events.txt'):
        if (result / name).read_text(encoding='utf-8').strip():
            findings.append(f'{name} contains records requiring review')
    return findings


def archive_result(result, log, batch, target, case):
    serial = str(target.get('expected_serial', '')).strip()
    if not serial or serial.upper() == 'N/A':
        ident = str(target.get('expected_uuid', 'MH221-8T')).strip()
    else:
        ident = serial
    ident = re.sub(r'[^A-Za-z0-9._-]+', '_', ident)
    part = re.sub(r'[^A-Za-z0-9._-]+', '_', str(target['expected_memory_part']).strip())
    tag = f"{ident}_{part}_{case}_formal_{result.name[:15]}"
    archives = ROOT / 'archives'
    archives.mkdir(exist_ok=True)
    path = archives / (tag + '.tar.gz')
    digest = hashlib.sha256()
    with tarfile.open(path, 'x:gz', compresslevel=1) as archive:
        archive.add(result, arcname=result.name)
        archive.add(log, arcname='launcher/' + log.name)
        archive.add(batch / 'plan.json', arcname='launcher/plan.json')
    with path.open('rb') as archive:
        for chunk in iter(lambda: archive.read(1024 * 1024), b''):
            digest.update(chunk)
    with path.with_suffix(path.suffix + '.sha256').open('x', encoding='ascii') as checksums:
        checksums.write(f'{digest.hexdigest()}  {path.name}\n')
    return str(path)


def main():
    os.umask(0o077)
    with open('/run/lock/memory_all_pressure.lock', 'a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        stamp = dt.datetime.now().astimezone().strftime('%Y%m%d_%H%M%S_%f')
        batch = ROOT / 'results' / (stamp + '_all_pressure')
        batch.mkdir(parents=True)
        target = json.loads((ROOT / 'target.json').read_text())
        save_json(
            batch / 'plan.json',
            {
                'created_at': time_now(),
                'target': target,
                'case_order': CASES,
                'seconds_per_case': DURATION,
                'bios_profile': 'operator confirmed (MCA=1, funnel=0, CE=1, PFEH=Enabled)',
                'handoff': 'Run 00008.01 -> 00009.01 -> 00010.01 automatically, halting immediately on any ECC/SEL/log anomaly',
            },
        )
        print('Batch: ' + str(batch), flush=True)
        for case_id, case in CASES:
            log = batch / (case + '_launcher.log')
            command = [
                sys.executable,
                '-u',
                str(ROOT / 'memory_suite.py'),
                'run',
                '--case',
                case,
                '--mode',
                'formal',
                '--bios-configured',
            ]
            record(batch, 'DISPATCHED', case_id=case_id, case=case, command=command, launcher=str(log))
            try:
                with log.open('x', encoding='utf-8') as output:
                    child = subprocess.run(command, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT)
                result = evidence_path(log, case)
                findings = review_result(result, case, child.returncode)
                save_json(
                    batch / (case + '_review.json'),
                    {'checked_at': time_now(), 'result': str(result), 'exit_code': child.returncode, 'findings': findings},
                )
                if findings:
                    record(batch, 'PAUSED', case_id=case_id, case=case, result=str(result), findings=findings)
                    return 1
                path = archive_result(result, log, batch, target, case)
                record(batch, 'EXECUTION_COMPLETE', case_id=case_id, case=case, result=str(result), archive=path)
            except Exception as error:
                record(batch, 'PAUSED', case_id=case_id, case=case, error=str(error), launcher=str(log))
                return 1
        record(batch, 'SEQUENCE_COMPLETE')
        return 0


if __name__ == '__main__':
    sys.exit(main())
