from pathlib import Path
p=Path(__file__).parent
s=(p/'capture_short.py').read_text(encoding='utf-8')
a=s.index('command=');b=s.index('\nr=subprocess.run',a)
s=s[:a]+'''command="find /root/"+names[0]+" /root/"+names[1]+" -path '*/cases/rebuild_physical_pull' -prune -o -type f -exec sha256sum {} + > /root/item09_short_snapshot.sha256 && tar -C /root --exclude='*/cases/rebuild_physical_pull' -czf - "+' '.join(names)+" item09_short_snapshot.sha256"
'''+s[b:]
s=s.replace("short_run_raw.tgz","short_run_final_raw.tgz").replace("captured_short_run'","captured_short_run_final'").replace("capture_sha256.json","capture_final_sha256.json")
s=s.replace("run=extract/names[1]",'''for line in (extract/'item09_short_snapshot.sha256').read_text().splitlines():
 digest,remote_path=line.split('  ',1)
 local=extract/remote_path.removeprefix('/root/')
 assert hashlib.sha256(local.read_bytes()).hexdigest()==digest,remote_path
print('REMOTE_LOCAL_SHA256=PASS')
run=extract/names[1]''')
(p/'capture_final_short.py').write_text(s,encoding='utf-8')