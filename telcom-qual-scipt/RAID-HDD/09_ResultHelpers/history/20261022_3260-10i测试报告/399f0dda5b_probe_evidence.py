from pathlib import Path
import json,collections
O=Path(__file__).parent
fs=json.loads((O/'files.json').read_text(encoding='utf-8'))
for top in sorted(set(Path(x['path']).parts[0] for x in fs if not x['path'].startswith('outputs'))):
 if not top[0].isdigit():continue
 print('\n###',top)
 a=[x for x in fs if Path(x['path']).parts[0]==top and not any(t in x['path'].lower() for t in ['node_modules','backup','备份','历史'])]
 dirs=collections.Counter(str(Path(x['path']).parent) for x in a)
 for d,n in dirs.items():
  if len(Path(d).parts)<=3: print('DIR',n,d)
 for x in a:
  p=Path(x['path'])
  if p.suffix.lower() in ['.txt','.log','.json','.csv','.xlsx','.gz'] and len(p.parts)<=4: print(x['size'],x['path'])
import fitz
from PIL import Image,ImageOps,ImageDraw
pdf=fitz.open(O/'reference.pdf'); imgs=[]
for i,p in enumerate(pdf):
 pix=p.get_pixmap(matrix=fitz.Matrix(1.2,1.2)); im=Image.frombytes('RGB',[pix.width,pix.height],pix.samples); im.save(O/f'reference_render/page-{i+1}.png') if (O/'reference_render').exists() else None
 im.thumbnail((250,350)); panel=Image.new('RGB',(270,380),'#ddd');panel.paste(im,((270-im.width)//2,20));ImageDraw.Draw(panel).text((10,360),str(i+1),fill='black');imgs.append(panel)
canvas=Image.new('RGB',(270*6,380*5),'white')
for i,im in enumerate(imgs):canvas.paste(im,((i%6)*270,(i//6)*380))
canvas.save(O/'reference_contact.png')
