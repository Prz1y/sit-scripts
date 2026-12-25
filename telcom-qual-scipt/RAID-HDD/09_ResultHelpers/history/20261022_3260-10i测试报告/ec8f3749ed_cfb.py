import struct
def streams(data):
 u=lambda b,o:struct.unpack_from('<I',b,o)[0]
 ss=1<<struct.unpack_from('<H',data,30)[0]
 sec=lambda n:data[(n+1)*ss:(n+2)*ss]
 dif=list(struct.unpack_from('<109I',data,76));did=u(data,68)
 while did<0xFFFFFFFA:
  a=struct.unpack('<'+str(ss//4)+'I',sec(did));dif+=list(a[:-1]);did=a[-1]
 fat=[]
 for i in dif[:u(data,44)]:fat+=list(struct.unpack('<'+str(ss//4)+'I',sec(i)))
 def chain(i,table):
  out=[];seen=set()
  while i<0xFFFFFFFA:
   if i in seen:raise ValueError('CFB cycle')
   seen.add(i);out.append(i);i=table[i]
  return out
 def read(i,size=None):
  b=b''.join(sec(j) for j in chain(i,fat));return b if size is None else b[:size]
 dr=read(u(data,48));entries=[]
 for o in range(0,len(dr),128):
  e=dr[o:o+128];n=struct.unpack_from('<H',e,64)[0]
  if n<2:continue
  entries.append((e[:n-2].decode('utf-16le'),e[66],u(e,116),struct.unpack_from('<Q',e,120)[0]))
 root=next(x for x in entries if x[1]==5);mini=read(root[2],root[3]);mf=read(u(data,60));mfat=list(struct.unpack('<'+str(len(mf)//4)+'I',mf)) if mf else []
 for name,typ,start,size in entries:
  if typ!=2:continue
  if size<4096:b=b''.join(mini[i*64:(i+1)*64] for i in chain(start,mfat))[:size]
  else:b=read(start,size)
  yield name,b
def extract_zip(data):
 for name,b in streams(data):
  if name=='\x01Ole10Native':
   pos=b.find(b'PK\x03\x04')
   if pos<0:raise ValueError('ZIP payload absent')
   # Native stream stores a length immediately before its payload.
   size=struct.unpack_from('<I',b,pos-4)[0]
   return b[pos:pos+size]
 raise ValueError('Ole10Native absent')
