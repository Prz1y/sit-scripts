from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
import hashlib,json,shutil
O=Path(__file__).parent; B=O.parent.parent; D=B/'交付'
P=D/'MH221-5T_灵达3260-10i新固件测试报告_V1.1.docx'
S=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
source=S/'21、OS兼容性测试/OS兼容性测试'
sha=lambda b:hashlib.sha256(b).hexdigest()
assert not (O/'revision.json').exists()
backup=O/('before_'+P.name);shutil.copy2(P,backup);assert sha(backup.read_bytes())==sha(P.read_bytes())
excluded=source/'Snipaste_2026-11-03_10-57-11.png'
files=sorted(p for p in source.iterdir() if p.is_file() and p!=excluded)
assert len(files)==12
assert sum(p.suffix=='.log' for p in files)==2
assert sum(p.suffix=='.png' for p in files)==10
package=O/'21_OS兼容性测试_成功证据.zip'
with ZipFile(package,'w',ZIP_DEFLATED) as z:
 for p in files:z.write(p,p.name)
with ZipFile(package) as z:
 assert z.testzip() is None
 for p in files:assert sha(z.read(p.name))==sha(p.read_bytes())
book=S/'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
r={'report':str(P),'before_sha256':sha(P.read_bytes()),'backup':str(backup),'source':str(source),'package':str(package),'package_sha256':sha(package.read_bytes()),'members':[{'name':p.name,'sha256':sha(p.read_bytes())} for p in files],'excluded_process_screenshot':str(excluded),'other_attachments':{str(p):sha(p.read_bytes()) for p in (D/'测试结果附件').glob('*.zip')},'workbook':str(book),'workbook_sha256':sha(book.read_bytes())}
assert len(r['other_attachments'])==23
(O/'revision.json').write_text(json.dumps(r,ensure_ascii=False,indent=2),encoding='utf-8')
print('PREPARED 12 original files; 23 existing attachments recorded; report backup verified')