from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from lxml import etree as E
from copy import deepcopy
import hashlib,json,re,sys
O=Path(__file__).parent;r=json.loads((O/'revision.json').read_text(encoding='utf-8'))
P=Path(r['report']);sha=lambda b:hashlib.sha256(b).hexdigest();assert sha(P.read_bytes())==r['before_sha256']
sys.path.insert(0,str(O.parent));from cfb import extract_zip
W='http://schemas.openxmlformats.org/wordprocessingml/2006/main';R='http://schemas.openxmlformats.org/officeDocument/2006/relationships';REL='http://schemas.openxmlformats.org/package/2006/relationships';V='urn:schemas-microsoft-com:vml';OLE='urn:schemas-microsoft-com:office:office';CT='http://schemas.openxmlformats.org/package/2006/content-types'
ns={'w':W};q=lambda s:'{'+W+'}'+s
text=lambda p:''.join(p.xpath('.//w:t/text()',namespaces=ns))
def replace(p,t):
 rp=p.find('.//'+q('rPr'));rp=deepcopy(rp) if rp is not None else None
 for c in list(p):
  if c.tag!=q('pPr'):p.remove(c)
 run=E.SubElement(p,q('r'))
 if rp is not None:run.append(rp)
 E.SubElement(run,q('t')).text=t
 return p
with ZipFile(P) as z:parts={n:z.read(n) for n in z.namelist()}
root=E.fromstring(parts['word/document.xml']);body=root.find(q('body'));ps=body.findall(q('p'))
i=next(i for i,p in enumerate(ps) if text(p)=='21.1 OS兼容性测试');assert text(ps[i+3])=='测试说明：OS兼容性测试验收通过，结果为PASS。'
old_desc=E.tostring(ps[i+3])
new_desc='测试说明：2026-11-03，host176（SN QMR805KC0006A）补测ctyunos 23.01 3，内核5.10.0-136.12.0.90.ctl3.x86_64。OS安装在3260-10i控制器下的JBOD SSD YRS1TSA00480YC（SN VDF25020800A002642，447.1 GiB）；安装完成后重启并成功登录。根分区/dev/mapper/ctyunos-root位于/dev/sdc3，系统盘路径对应0000:41:00.1。ps3stor 2.9.0.13已加载，已安装模块、运行模块及initramfs模块版本一致；系统状态running，失败服务数为0。ps3cli识别3260-10i控制器，两控制器功能健康状态均为Optimal。本项测试通过，结果为PASS。'
replace(ps[i+3],new_desc)
# Match the established attachment caption and icon layout.
label=deepcopy(next(p for p in ps if text(p).startswith('附件 20_')));replace(label,'附件 21_OS兼容性测试_成功证据.zip')
rels=E.fromstring(parts['word/_rels/document.xml.rels']);ids={e.get('Id') for e in rels}
with ZipFile(O/'attachment.docx') as z:
 ar=E.fromstring(z.read('word/document.xml'));obj=deepcopy(ar.xpath('//w:p[w:r/w:object]',namespaces=ns)[0]);ars=E.fromstring(z.read('word/_rels/document.xml.rels'));amap={e.get('Id'):e for e in ars}
 for e in obj.iter():
  key='{'+R+'}id'
  if key not in e.attrib:continue
  rr=amap[e.get(key)];num=500
  while f'rId{num}' in ids:num+=1
  rid=f'rId{num}';ids.add(rid);e.set(key,rid);target=rr.get('Target')
  dest='embeddings/os_compatibility21.bin' if '/oleObject' in rr.get('Type') else 'media/os21_'+Path(target).name
  assert 'word/'+dest not in parts
  parts['word/'+dest]=z.read('word/'+target)
  E.SubElement(rels,'{'+REL+'}Relationship',Id=rid,Type=rr.get('Type'),Target=dest)
 # Merge only missing content type defaults required by the new parts.
 ct=E.fromstring(parts['[Content_Types].xml']);act=E.fromstring(z.read('[Content_Types].xml'))
 for ext in {Path(k).suffix.lstrip('.') for k in parts if k.startswith(('word/media/os21_','word/embeddings/os_compatibility21'))}:
  if not any(e.get('Extension')==ext for e in ct):ct.append(deepcopy(next(e for e in act if e.get('Extension')==ext)))
 parts['[Content_Types].xml']=E.tostring(ct,xml_declaration=True,encoding='UTF-8',standalone=True)
# The original icon size is kept to avoid adding a larger attachment icon.
shapes=root.findall('.//{'+V+'}shape');nums=[int(m.group(1)) for s in shapes if (m:=re.match(r'_x0000_i(\d+)',s.get('id','')))]
shapeid='_x0000_i'+str(max(nums,default=1024)+1)
for e in list(obj.iter()):
 if e.tag=='{'+V+'}shapetype':e.getparent().remove(e)
 elif e.tag=='{'+V+'}shape':e.set('id',shapeid);e.set('style','width:64pt;height:46pt')
 elif e.tag=='{'+OLE+'}OLEObject':e.set('ShapeID',shapeid);e.set('ObjectID','_1900000021')
ps[i+3].addnext(label);label.addnext(obj)
parts['word/document.xml']=E.tostring(root,xml_declaration=True,encoding='UTF-8',standalone=True)
parts['word/_rels/document.xml.rels']=E.tostring(rels,xml_declaration=True,encoding='UTF-8',standalone=True)
out=O/P.name
with ZipFile(out,'w',ZIP_DEFLATED) as z:
 for n,b in parts.items():z.writestr(n,b)
# Exact preservation check for every prior document body node outside the amended description.
with ZipFile(P) as old,ZipFile(out) as new:
 assert new.testzip() is None
 oldroot=E.fromstring(old.read('word/document.xml'));check=deepcopy(root);checkbody=check.find(q('body'))
 cps=checkbody.findall(q('p'));j=next(j for j,p in enumerate(cps) if text(p)=='21.1 OS兼容性测试')
 checkbody.replace(cps[j+3],E.fromstring(old_desc));checkbody.remove(cps[j+4]);checkbody.remove(cps[j+5])
 assert E.tostring(check)==E.tostring(oldroot)
 allowed={'word/document.xml','word/_rels/document.xml.rels','[Content_Types].xml'}
 changed=[n for n in old.namelist() if new.read(n)!=old.read(n)]
 assert set(changed)<=allowed
 for n in old.namelist():
  if n.startswith('word/embeddings/'):assert new.read(n)==old.read(n),n
 assert sha(extract_zip(new.read('word/embeddings/os_compatibility21.bin')))==r['package_sha256']
 assert len(root.xpath('//w:object',namespaces=ns))==24
r.update(staged_report=str(out),report_sha256=sha(out.read_bytes()),new_description=new_desc,old_embeddings_preserved=23,changed_existing_parts=changed)
(O/'revision.json').write_text(json.dumps(r,ensure_ascii=False,indent=2),encoding='utf-8')
print('STAGED_OK 24 embedded packages; all 23 prior embeddings unchanged; only OS21 body content amended')