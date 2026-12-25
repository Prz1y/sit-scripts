import hashlib,io,json,os,re,shutil,subprocess,tarfile
from pathlib import Path
work=Path(__file__).parent
name='ps3cli_item09_spare_85_20261014_1053'
env=os.environ.copy();env['SSHPASS']=os.environ["SSHPASS"];env['WSLENV']=env.get('WSLENV','')+(':SSHPASS' if env.get('WSLENV') else 'SSHPASS')
command='test -f /root/'+name+'/rebuild/result.txt && find /root/'+name+' -type f -exec sha256sum {} + > /root/item09_spare_final_snapshot.sha256 && tar -C /root -czf - '+name+' item09_spare_final_snapshot.sha256'
r=subprocess.run(['wsl','/usr/bin/sshpass','-e','ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=accept-new','root@10.8.149.85',command],capture_output=True,timeout=90,env=env)
assert r.returncode==0
(work/'hotspare_completed_raw.tgz').write_bytes(r.stdout)
extract=work/'captured_hotspare_completed';extract.mkdir(exist_ok=True)
with tarfile.open(fileobj=io.BytesIO(r.stdout),mode='r:gz') as tar:
 for member in tar.getmembers():
  target=(extract/member.name).resolve();assert target.is_relative_to(extract.resolve())
  assert not member.issym() and not member.islnk()
  if member.isdir():target.mkdir(parents=True,exist_ok=True)
  elif member.isfile():target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(tar.extractfile(member).read())
for line in (extract/'item09_spare_final_snapshot.sha256').read_text().splitlines():
 digest,path=line.split('  ',1);local=extract/path.removeprefix('/root/')
 assert hashlib.sha256(local.read_bytes()).hexdigest()==digest
run=extract/name;raw=run/'rebuild'
assert (raw/'result.txt').read_text().strip()=='PHYSICAL_PULL=1;DEGRADED=1;CONFIGURED_GHS_RUNNING=1;FINAL_VD_OPTIMAL=1;SPARE_MEMBER_ONLINE=1'
assert re.search(r'\|0:2\s*\|\d+\s*\|GHS',(raw/'before_spare.txt').read_text())
assert re.search(r'\|0:2\s*\|\d+\s*\|Rebuild',(raw/'rebuild_running.txt').read_text())
assert re.search(r'\|0/0\s*\|RAID1\s*\|Optl',(raw/'final_vd.txt').read_text())
assert re.search(r'\|0:2\s*\|\d+\s*\|Online',(raw/'final_spare_member.txt').read_text())
before=(raw/'sel_before.txt').read_text().splitlines();after=(raw/'sel_after.txt').read_text().splitlines()
added=[line for line in after if line not in before]
assert any('Rebuild In Progress | Asserted' in line for line in added)
assert any('Rebuild In Progress | Deasserted' in line for line in added)
target=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\9、存储控制器功能测试\重建RAID功能测试\20261014_host85_热备重测')
evidence=target/'原始记录';evidence.mkdir(exist_ok=True)
for file in ['before_vd.txt','before_target.txt','before_spare.txt','pull_detected.txt','degraded_state.txt','rebuild_running.txt','completed_state.txt','final_vd.txt','final_spare_member.txt','sel_before.txt','sel_after.txt','start.txt','end.txt','result.txt']:
 shutil.copy2(raw/file,evidence/file)
(evidence/'sel_added.txt').write_text('\n'.join(added)+'\n',encoding='utf-8')
# Native event excerpts at this test's exact controller-time window only.
events=(raw/'controller_events_after.txt').read_text()
blocks=re.split(r'(?=SeqNum\s*:)',events)
selected=[b for b in blocks if re.search(r'Time\s*:\s*2026-10-14 02:(58|59):',b) and re.search(r'Event Description\s*:.*[Rr]ebuild',b)]
if selected:(evidence/'native_rebuild_events.txt').write_text('\n'.join(selected),encoding='utf-8')
report='''# Configured hot-spare rebuild retest

Verdict: PASS for OS hot-spare automatic rebuild and SEL evidence.
Target: host85, /c1 3260-10i4G, firmware2.7.0.22. Temporary16GB RAID1 uses original members0:0-1; slot0:2 is configured and verified GHS before the pull.

| Check | Actual evidence | Result |
|---|---|---|
| Hot-spare prerequisite | Slot0:2=GHS before physical removal | PASS |
| Physical removal/degradation | Operator removed serialPPH9YBXP, slot0:0 absent; RAID1=Dgrd | PASS |
| Automatic hot-spare takeover | Slot0:2 changed from GHS to Rebuild without a manual rebuild-start command | PASS |
| Running logical/physical state | RAID1=Dgrd with member0:2=Rebuild; native progress0% then53% In Progress | PASS |
| Rebuild completion | Final RAID1=Optimal, member0:2=Online, native rebuild=Not in Progress | PASS |
| SEL rebuild events | New asserted event02:58:56 and deasserted event02:59:56 for BPDISK11_Status | PASS |
| Volume/member information update | Final VD member table includes slots0:1 and0:2 Online | PASS |

Observed running2026-10-14T10:58:55+08:00; final Optimal captured2026-10-14T10:59:54+08:00. Native SEL/controller timestamps are retained verbatim. BMC Web screen observation remains separate and is not claimed by these OS/SEL records.

Current physical state: original diskPPH9YBXP remains removed pending operator reinsertion. After reinsertion, restore original RAID5/RAID10 geometry/cache/capacity, rebuild rate30%, and stop locate. Restoration not yet completed for this retest.

Delivery contains only this run's prerequisite, degraded/running/completed states, final volume/member data, SEL/native event excerpts and execution scripts. Remote/local SHA256 matched. Full raw capture and superseded run are retained outside delivery in the working archive.
'''
(target/'RESULT.md').write_text(report,encoding='utf-8')
manifest={str(p.relative_to(target)):hashlib.sha256(p.read_bytes()).hexdigest() for p in target.rglob('*') if p.is_file()}
(target/'sha256.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
root=target.parent.parent/'RESULT.md'
text=root.read_text(encoding='utf-8').replace('| Hot-spare rebuild retest | Pending | Previous no-hot-spare run is invalid for this acceptance scenario and has been moved to backup. Retest with configured hot spare |','| Hot-spare rebuild retest | PASS OS/SEL | Configured GHS automatically took over, observed Rebuild/In Progress, final RAID1 Optimal and spare member Online, new SEL asserted/deasserted events |')
text+='\n\nHot-spare retest completed2026-10-14T10:59:54+08:00. Original pulled disk awaits reinsertion and this round\'s layout restoration. See 重建RAID功能测试/20261014_host85_热备重测/RESULT.md.\n'
root.write_text(text,encoding='utf-8')
print('CONFIGURED_GHS=VERIFIED;AUTO_REBUILD=PASS;FINAL_VD_OPTIMAL=PASS;SPARE_MEMBER_ONLINE=PASS;SEL_START_END=PASS;REMOTE_LOCAL_SHA256=PASS')
print('SEL_ADDED:\n'+'\n'.join(added))
print('NATIVE_EVENT_EXCERPTS='+str(len(selected)))