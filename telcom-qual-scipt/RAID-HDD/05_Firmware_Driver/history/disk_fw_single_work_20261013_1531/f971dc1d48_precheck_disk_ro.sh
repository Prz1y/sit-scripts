#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
dmidecode -s system-serial-number
python3 - <<'PY'
import os,re
from pathlib import Path
excluded=set();p=os.getpid()
while p>1:
 excluded.add(p)
 try:p=int(Path('/proc/%d/stat'%p).read_text().split(') ')[1].split()[1])
 except Exception:break
hits=[]
for d in Path('/proc').iterdir():
 if not d.name.isdigit() or int(d.name) in excluded:continue
 try:
  raw=d.joinpath('cmdline').read_bytes().decode(errors='replace').replace('\0',' ')
  comm=d.joinpath('comm').read_text().strip()
  if re.search(r'\bfio\b|ctyun_reboot|cycle_test|stressapptest|memtester|badblocks|pangu|raid.*test|fio.*test',raw,re.I):hits.append((d.name,comm))
 except OSError:pass
for pid,comm in hits:print('ACTIVE_CANDIDATE=%s %s'%(pid,comm))
print('ACTIVE_TEST_CANDIDATES=%d'%len(hits))
if hits:raise SystemExit(20)
PY
tmux list-panes -a -F '#{session_name} #{pane_pid} #{pane_current_command}' 2>/dev/null || true
ps3cli /call show all
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
lsscsi
command -v smartctl || true
smartctl --version
ps3cli /c1 /e65 /s4 download help
ps3cli /c1 /e65 /sall show all
