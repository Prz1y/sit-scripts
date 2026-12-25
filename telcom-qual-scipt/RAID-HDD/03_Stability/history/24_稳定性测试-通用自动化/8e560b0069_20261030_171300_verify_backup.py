import hashlib
from pathlib import Path
base=Path(r'24、稳定性测试-通用自动化/10i/REBOOT_20261030_164903_12x20T_500')
local=base/'20261030_171300_preexisting_cycle_test'
remote=(base/'20261030_171300_archive_remote_sha.txt').read_text(encoding='utf-8').splitlines()
expected={}
for line in remote:
 h, raw=line.split(None,1); raw=raw.strip().lstrip('*'); prefix='/home/root/202511261/'
 if not raw.startswith(prefix): raise SystemExit('unexpected remote path: '+raw)
 expected[raw[len(prefix):]]=h
actual={p.relative_to(local).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in local.rglob('*') if p.is_file()}
missing=set(expected)-set(actual); extra=set(actual)-set(expected); bad=[k for k in expected.keys()&actual.keys() if expected[k]!=actual[k]]
out='REMOTE_FILES=%d LOCAL_FILES=%d MISSING=%s EXTRA=%s HASH_MISMATCH=%s BACKUP_MATCH=%s\n'%(len(expected),len(actual),sorted(missing),sorted(extra),sorted(bad),not(missing or extra or bad))
(base/'20261030_171300_backup_verification.log').write_text(out,encoding='utf-8')
print(out,end='')
if missing or extra or bad: raise SystemExit(1)