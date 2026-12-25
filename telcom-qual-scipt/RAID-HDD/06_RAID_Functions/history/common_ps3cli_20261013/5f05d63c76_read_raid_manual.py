from pypdf import PdfReader
from pathlib import Path
r=PdfReader(r'D:\working2\文档\RAID控制卡 用户指南(Arm) 19.pdf')
texts=[p.extract_text() or '' for p in r.pages]
Path(__file__).with_name('raid_control_manual.txt').write_text('\n'.join(f'PAGE={i+1}\n'+t for i,t in enumerate(texts)),encoding='utf-8')
print('PAGES='+str(len(texts)))
for i,t in enumerate(texts):
 if any(k in t.lower() for k in ['start erase','sanitize','擦除','巡检','set offline','set online']):
  print('PAGE='+str(i+1));print(t[:6000])