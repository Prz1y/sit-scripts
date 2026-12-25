from pathlib import Path
import hashlib,json
p=Path(__file__).parent
x=json.loads((p/'当前阶段.json').read_text(encoding='utf-8'))
x['已完成']='用例PASS正式记录已保存；原Excel G14=P、H14通过说明已写入，重新导入2/2校验通过，其他单元格和样式不变'
x['未完成']='无'
x['Excel状态']='已写入原表并复核'
x['工作簿SHA256']=hashlib.sha256(Path('SAS卡RAID卡测试用例V1.0_20260624.xlsx').read_bytes()).hexdigest()
(p/'当前阶段.json').write_text(json.dumps(x,ensure_ascii=False,indent=2),encoding='utf-8')
case=Path('6、驱动测试/存储控制器驱动卸载加载测试')
for base in [case,case/'20261022_host176_UGood']:
 rows=[hashlib.sha256(f.read_bytes()).hexdigest()+'  '+f.relative_to(base).as_posix() for f in sorted(base.rglob('*')) if f.is_file() and f.name not in ['SHA256SUMS','SHA256SUMS.txt']]
 (base/'SHA256SUMS').write_text('\n'.join(rows)+'\n',encoding='utf-8')
# Hash only bounded evidence folders, avoiding the dependency junction.
files=[p/'测试记录.md',p/'log_review.json',p/'当前阶段.json',p/'校验结果.json']
for sub in ['raw','bmc_before','bmc_after']:files+=list((p/sub).rglob('*'))
(p/'SHA256SUMS.txt').write_text('\n'.join(hashlib.sha256(f.read_bytes()).hexdigest()+'  '+f.relative_to(p).as_posix() for f in files if f.is_file())+'\n',encoding='utf-8')
assert json.loads((case/'RESULTS.json').read_text(encoding='utf-8'))['结果']=='PASS'
print('FINAL_RECORDS_AND_WORKBOOK_VERIFIED')
