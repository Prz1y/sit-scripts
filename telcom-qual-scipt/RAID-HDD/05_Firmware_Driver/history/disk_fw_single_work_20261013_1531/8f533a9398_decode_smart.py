import json,re,sys
from pathlib import Path

def decode(text):
 m=re.search(r'Smart Data Info[^=]*=\s*((?:[0-9A-Fa-f]{2}(?:[ \t\r\n]+|$))+)',text)
 if not m:raise ValueError('SMART data not found')
 data=bytes.fromhex(m.group(1))
 if len(data)!=512:raise ValueError('SMART length is '+str(len(data)))
 if sum(data)%256:raise ValueError('SMART checksum failed')
 attrs={}
 for offset in range(2,362,12):
  entry=data[offset:offset+12];aid=entry[0]
  if not aid:continue
  attrs[str(aid)]={'current':entry[3],'worst':entry[4],'flags':int.from_bytes(entry[1:3],'little'),'raw':int.from_bytes(entry[5:11],'little'),'raw_hex':entry[5:11].hex()}
 return {'bytes':len(data),'checksum_valid':True,'attributes':attrs}
if __name__=='__main__':
 result=decode(Path(sys.argv[1]).read_text(encoding='utf-8',errors='replace'))
 if len(sys.argv)>2:Path(sys.argv[2]).write_text(json.dumps(result,indent=2),encoding='utf-8')
 print(json.dumps(result,indent=2))