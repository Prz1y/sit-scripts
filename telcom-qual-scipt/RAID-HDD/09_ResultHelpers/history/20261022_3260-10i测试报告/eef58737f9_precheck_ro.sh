#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
printf 'OBSERVATION_TIME='; date -Is
printf 'SERIAL='; dmidecode -s system-serial-number
python3 - <<'PY'
import os,re
from pathlib import Path
excluded=set(); p=os.getpid()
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
printf '\nTMUX\n'
tmux list-panes -a -F '#{session_name} #{pane_pid} #{pane_current_command}' 2>/dev/null || true
printf '\nCONTROLLERS\n'; ps3cli /call show all
printf '\nBLOCK_DEVICES\n'; lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
printf '\nSCSI\n'; lsscsi
printf '\nROOT_SOURCE\n'; findmnt /
printf '\nLOG_CAPABILITIES\n'
for p in /var/log/messages /var/log/syslog; do if [ -r "$p" ]; then stat -c '%n size=%s' "$p"; fi; done
command -v ipmitool || true
printf '\nBMC_MC\n'; ipmitool mc info
printf '\nSEL\n'; ipmitool sel elist
printf '\nDOWNLOAD_HELP\n'; ps3cli /c1 download help
printf '\nRESTART_HELP\n'; ps3cli /c1 restart help
