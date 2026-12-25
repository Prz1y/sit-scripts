#!/bin/bash
set -u
printf '%s\n' '=== READ_ONLY_PROCESS_GATE ==='
date --iso-8601=seconds
printf 'system_serial='; dmidecode -s system-serial-number 2>/dev/null
python3 - <<'PY'
import os, re
from pathlib import Path
excluded=set()
p=os.getpid()
while p>1:
    excluded.add(p)
    try: p=int(Path('/proc/%d/stat'%p).read_text().split(') ')[1].split()[1])
    except Exception: break
hits=[]
for d in Path('/proc').iterdir():
    if not d.name.isdigit() or int(d.name) in excluded: continue
    try:
        a=d.joinpath('cmdline').read_bytes().decode(errors='replace').split('\0')
        comm=d.joinpath('comm').read_text().strip()
        raw=' '.join(a)
        if re.search(r'\bfio\b|ctyun_reboot|cycle_test|stressapptest|memtester|badblocks|pangu|raid.*test|fio.*test',raw,re.I):
            hits.append((d.name,comm,[os.path.basename(x) for x in a[:2] if x and not x.startswith('-')]))
    except (OSError,ValueError): pass
for pid,comm,names in hits: print('candidate_pid=%s comm=%s labels=%s'%(pid,comm,','.join(names)))
print('ACTIVE_TEST_CANDIDATES=%d'%len(hits))
PY
printf '%s\n' '=== TMUX_SESSION_NAMES_AND_CURRENT_COMMAND ==='
tmux list-panes -a -F '#{session_name} #{pane_pid} #{pane_current_command}' 2>/dev/null || true
printf '%s\n' '=== END_PROCESS_GATE ==='
