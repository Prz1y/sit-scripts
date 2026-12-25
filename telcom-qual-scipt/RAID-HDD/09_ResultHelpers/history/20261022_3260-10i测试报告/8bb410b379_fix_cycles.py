from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
import json,tarfile,io,hashlib
O=Path(__file__).parent;D=O.parent/'交付';R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
ledger=json.loads((O/'evidence_ledger.json').read_text(encoding='utf-8'));ledger=[x for x in ledger if x['project']!=24]
out=D/'测试结果附件'/'24_稳定性测试_成功证据.zip';n=0
with ZipFile(out,'w',ZIP_DEFLATED,compresslevel=6) as z:
 for p in (R/'24、稳定性测试-通用自动化'/'10i').glob('*.tar.gz'):
  with tarfile.open(p) as t:
   for m in t.getmembers():
    if not m.isfile():continue
    def add(name,b,src):
     global n
     if not b:return
     z.writestr(name,b);n+=1;ledger.append({'project':24,'source':src,'member':name,'sha256':hashlib.sha256(b).hexdigest(),'bytes':len(b),'package':out.name})
    prefix=p.name.removesuffix('.tar.gz')
    if Path(m.name).name in ['loop_count.log','disk_stress.log']:add(prefix+'/'+Path(m.name).name,t.extractfile(m).read(),str(p)+'::'+m.name)
    if not any(x in m.name for x in ['3.SDR_elist_log.zip','4.SEL_elist_log.zip','5.Disk_info_log.zip']):continue
    with ZipFile(io.BytesIO(t.extractfile(m).read())) as nested:
     for info in nested.infolist():
      if info.is_dir():continue
      add(prefix+'/'+Path(m.name).stem+'/'+info.filename,nested.read(info.filename),str(p)+'::'+m.name+'::'+info.filename)
groups=json.loads((O/'groups.json').read_text(encoding='utf-8'));groups['24']['count']=n
(O/'groups.json').write_text(json.dumps(groups,ensure_ascii=False,indent=2),encoding='utf-8');(O/'evidence_ledger.json').write_text(json.dumps(ledger,ensure_ascii=False,indent=2),encoding='utf-8')
with ZipFile(out) as z:assert z.testzip() is None
print('STABILITY',n,out.stat().st_size)
