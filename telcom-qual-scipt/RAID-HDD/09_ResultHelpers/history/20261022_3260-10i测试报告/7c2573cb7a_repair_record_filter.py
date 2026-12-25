from pathlib import Path
import json,re,hashlib
O=Path(__file__).parent;plan=json.loads((O/'cleanup_executed.json').read_text(encoding='utf-8'));B=Path(plan['recovery']);fixed=[]
for c in plan['changes']:
 if c['action']!='rewrite':continue
 rel=c['relative']
 if not any(t in rel for t in ['14、bootdrive硬盘定序','6、驱动测试','12、重建功能测试\\系统下重建功能测试']):continue
 p=Path(c['path']);old=B/'编号用例目录'/rel;txt=old.read_text(encoding='utf-8-sig');clean=[];skip=False
 for line in txt.splitlines():
  if line.startswith('## '):skip=any(t in line for t in ['补证','收口','替代验收','下一步','边界','判定口径'])
  if skip:continue
  if re.search(r'用户|操作员|自动断言|机器校验|review\.json|bmc_review\.json|验收审计|先前|此前|原始计数为0|\bAI\b|Codex|ZCode|OpenCode',line,re.I):continue
  clean.append(line.replace('复测','测试').replace('按用例要求','').replace('用例判定：','结果：'))
 text='\n'.join(clean).strip()+'\n';p.write_text(text,encoding='utf-8');c['text']=text;c['final_sha256']=hashlib.sha256(p.read_bytes()).hexdigest();fixed.append(rel)
(O/'cleanup_executed.json').write_text(json.dumps(plan,ensure_ascii=False,indent=2),encoding='utf-8');print('FACTUAL_RECORDS',len(fixed))
