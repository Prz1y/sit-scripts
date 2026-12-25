#!/bin/bash
set -u
export LC_ALL=C
printf '\nCLOCK_BASELINE\n';date -Is;date -u -Is;date +%s;timedatectl;ipmitool sel time get
printf '\nMESSAGES_ALL_RELEVANT_ERRORS\n'
for f in /var/log/messages /var/log/messages-202610*;do
 [[ -f "$f" ]] || continue
 echo "FILE=$f"
 grep -aEin 'sync.?flood|hardware error|machine check|aer:|pcie.*(error|fatal)|ps3.*(error|fail|reset|timeout)|I/O error|DID_NO_CONNECT|panic|watchdog.*(lockup|timeout)' "$f" | tail -450
done
printf '\nRAS_DATABASE\n'
python3 - <<'PY'
import sqlite3,pathlib
p=pathlib.Path('/var/lib/rasdaemon/ras-mc_event.db')
print('database_exists',p.exists())
if p.exists():
 c=sqlite3.connect('file:'+str(p)+'?mode=ro',uri=True)
 for (t,) in c.execute("select name from sqlite_master where type='table'"):
  if t=='sqlite_sequence':continue
  n=c.execute('select count(*) from "'+t+'"').fetchone()[0]
  print('TABLE',t,'COUNT',n)
  if n and any(x in t.lower() for x in ['mce','aer','mc_event','extlog']):
   q=c.execute('select * from "'+t+'" order by rowid desc limit 15')
   print([x[0] for x in q.description])
   for row in q:print(row)
PY
printf '\nMONITOR_RUNTIME\n';tmux ls 2>/dev/null;pgrep -af '^bash /root/ps3cli_erase_patrol_20261013_1728/monitor_erase_patrol.sh$' || true
printf '\nCURRENT_CONTROLLER_STATE\n'
timeout 20 ps3cli /c1 /vall show
timeout 20 ps3cli /c1 /e65 /s6 show erase
timeout 20 ps3cli /c1 show patrolread
timeout 20 ps3cli /c1 /e65 /sall show patrolread
exit 0