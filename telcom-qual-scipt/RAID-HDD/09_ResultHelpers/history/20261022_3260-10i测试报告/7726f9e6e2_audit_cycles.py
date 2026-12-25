from pathlib import Path
import tarfile,zipfile,io,re
R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\24、稳定性测试-通用自动化\10i')
for p in R.glob('*.tar.gz'):
 print('\nTAR',p.name)
 with tarfile.open(p) as t:
  for m in t.getmembers():
   if m.name.endswith('cycle_info.log'):
    s=t.extractfile(m).read().decode(errors='replace');print('loops',len(re.findall('Test Loops',s)));print(s[s.rfind('Test Summary'):])
   if m.name.endswith('error_log.zip'):
    with zipfile.ZipFile(io.BytesIO(t.extractfile(m).read())) as z:
     ns=z.namelist();print('ERROR members',len(ns),ns[:8])
     for n in ns[:3]:
      if not n.endswith('/'):print(n,z.read(n).decode(errors='replace')[:1800])
