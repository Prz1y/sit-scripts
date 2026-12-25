from pathlib import Path
import json,datetime,time,sys
from PIL import Image,ImageDraw,ImageFont
from remote import connect
TASK=Path(__file__).parent;data=json.loads((TASK/'outcomes.json').read_text('utf8'));c=connect()
font=ImageFont.truetype('C:/Windows/Fonts/consola.ttf',18)
try:
 for r,item in data.items():
  if len(sys.argv)>1 and r not in sys.argv[1:]:continue
  if item.get('historical'):continue
  command=f'python3 /root/ctc768_reuse_20261102_1540/show_results.py {r}'
  _,o,e=c.exec_command(command);out=o.read().decode('utf8');err=e.read().decode('utf8');rc=o.channel.recv_exit_status();assert rc==0,err
  log=Path(item['path']);(log/'display_summary.log').write_text('COMMAND: '+command+'\n'+out+'\nEXIT_CODE=0\n',encoding='utf8')
  lines=['[root@localhost ~]# '+command]+out.splitlines()
  width=max(1100,max(int(font.getlength(x)) for x in lines)+40)
  img=Image.new('RGB',(width,36+len(lines)*26),'black');draw=ImageDraw.Draw(img)
  for i,line in enumerate(lines):draw.text((20,18+i*26),line,font=font,fill='#dddddd')
  folder=log.parent.parent/'截图';folder.mkdir(exist_ok=True)
  filename=datetime.datetime.now().strftime('%Y%m%d%H%M%S')+'.png'
  if (folder/filename).exists():filename=(datetime.datetime.now()+datetime.timedelta(seconds=1)).strftime('%Y%m%d%H%M%S')+'.png'
  img.save(folder/filename)
  print('SCREENSHOT R'+r,filename)
finally:c.close()
