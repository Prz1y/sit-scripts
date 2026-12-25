from pathlib import Path
import pypdfium2 as pdfium
from PIL import Image,ImageDraw
import sys
p=Path(sys.argv[1]);out=p.parent/(p.stem+'_pages');out.mkdir(exist_ok=True)
pdf=pdfium.PdfDocument(str(p));thumbs=[]
for i in range(len(pdf)):
 im=pdf[i].render(scale=1.6).to_pil().convert('RGB');im.save(out/f'page-{i+1}.png');im.thumbnail((260,365))
 a=Image.new('RGB',(280,395),'#ddd');a.paste(im,((280-im.width)//2,5));ImageDraw.Draw(a).text((10,375),str(i+1),fill='black');thumbs.append(a)
for start in range(0,len(thumbs),20):
 batch=thumbs[start:start+20];can=Image.new('RGB',(280*5,395*((len(batch)+4)//5)),'white')
 for i,im in enumerate(batch):can.paste(im,((i%5)*280,(i//5)*395))
 can.save(out/f'contact-{start//20+1}.png')
print('PAGES',len(pdf),out)
