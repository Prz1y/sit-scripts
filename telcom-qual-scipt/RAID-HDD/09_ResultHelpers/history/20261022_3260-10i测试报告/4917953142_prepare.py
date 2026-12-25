from pathlib import Path
from lxml import etree as E
from zipfile import ZipFile
import json,collections,hashlib,tarfile,re
O=Path(__file__).parent; R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
fs=json.loads((O/'files.json').read_text(encoding='utf-8'))
for prefix in ['outputs\\20261021_host176_热备_Copyback_重建','outputs\\20261021_host176_bootdrive','outputs\\20261021_host176_bootdrive_JBOD','outputs\\20261022_硬盘同版本FW六次刷新','6、驱动测试','22、性能测试']:
 a=[x for x in fs if x['path'].startswith(prefix) and not any(q in x['path'].lower() for q in ['node_modules','backup','备份','历史'])]
 print('\nROOT',prefix)
 ds=collections.Counter(str(Path(x['path']).parent) for x in a)
 for d,n in ds.items():
  if len(Path(d).parts)<=4:print(n,d)
for f in (R/'24、稳定性测试-通用自动化'/'10i').glob('*.tar.gz'):
 with tarfile.open(f) as t:
  ns=t.getnames(); print('TAR',f.name,'count',len(ns))
  for n in ns:
   if n.endswith('cycle_info.log'):
    text=t.extractfile(n).read().decode('utf-8',errors='replace');(O/(f.name+'.cycle.txt')).write_text(text,encoding='utf-8');print(text[:250],text[-2200:])
with ZipFile(Path(r'D:\xwechat_files\wxid_s5siag7v8iat22_2a8f\msg\file\2026-07\天翼云紫金NVME测试报告_亿联6.4T.docx')) as z:
 ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'};root=E.fromstring(z.read('word/document.xml'))
 print('SECTIONS',[E.tostring(x).decode() for x in root.findall('.//w:sectPr',ns)])
 for i in [0,2,3,4,6,13]:print('STYLE',i,E.tostring(root.find('w:body',ns)[i]).decode()[:2500])
