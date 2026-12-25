from pathlib import Path
import os,re,subprocess,hashlib,datetime
src=Path(__file__).with_name('remote_common.py').read_text(encoding='utf-8');exec(src.split('source=root/sys.argv[1]')[0])
env=os.environ.copy();env['SSHPASS']=password;env['WSLENV']=env.get('WSLENV','')+':SSHPASS/u'
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','root@'+target]
cmd='tar -C / -czf - var/log/messages var/log/wtmp root/ps3cli_erase_patrol_20261013_1728/monitor/terminal_raw.txt root/ps3cli_erase_patrol_20261013_1728/monitor/erase_20261013_222657.txt root/ps3cli_erase_patrol_20261013_1728/monitor/patrol_20261013_222657.txt'
r=subprocess.run(ssh+[cmd],env=env,capture_output=True,timeout=45)
r.check_returncode();out=Path(__file__).parent/'syncflood_raw_20261014.tar.gz';out.write_bytes(r.stdout)
out.with_suffix(out.suffix+'.sha256').write_text(hashlib.sha256(r.stdout).hexdigest()+'  '+out.name+'\n',encoding='utf-8')
print('RAW_ARCHIVE_SAVED bytes='+str(len(r.stdout)))
note=Path(__file__).parent/'LOG_REVIEW_20261014.md'
note.write_text('''# Read-only log review

Host serial QMR805KC0006A. OS sample time 2026-10-14 08:54:45 +0800. Remote LAN IPMI client and in-band IPMI display the same SEL records with an 8-hour difference; do not treat prior remote 16:44/16:48 display as reconciled OS time. No clock settings were changed.

Screenshot kernel timestamp 11805.619615 matches messages at Oct13 17:06:23. The executed transcript shows original VD0 deletion at17:06:18 and 1GB temporary RAID0 creation at17:06:22. This establishes temporal association with the short RAID command test, before erase launched at17:32. It does not establish the cause of SyncFlood.

Current/preserved kernel/messages search found no SyncFlood, explicit MCA hardware-error record or PCIe AER fatal record. Previous boot journal unavailable; pstore empty; checked rasdaemon database path absent. SEL contains only five post-clear records. Cause remains unconfirmed, not excluded.

Monitor last intact snapshot Oct13 22:26:57, erase21%; terminal has trailing null bytes. No completion/restoration files and no monitor process/session. Current native erase64%, ETA8h28m. Native patrol slot12/13/14/15 at73/70/67/65%. RAID0/5/10 Optimal, RAID1 absent. Native controller work persists; OS monitor/restoration worker stopped. No erase abort, patrol restart, array change, log clear or power operation was performed during this read-only review.
''',encoding='utf-8')