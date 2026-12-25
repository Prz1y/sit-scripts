from pathlib import Path
import re,json
p=Path('outputs/20261022_驱动卸载加载复测');src=Path('outputs/20261022_GHS_Copyback收口')
changes={'G14':'P','H14':'PASS，2026-10-22，176。\n12盘UGood、无VD；ps3stor 2.9.0.13。\n卸载/加载退出码均为0，绑定及参数恢复一致。\n系统日志无相关故障error/fail/warning。\nBMC审计日志及SEL无新增，系统盘正常。'}
s=(src/'update.mjs').read_text(encoding='utf-8');a=s.index('if(s.getRange(');b=s.index('if(process.argv',a)
s=s[:a]+"if(s.getRange('C14').values[0][0]!=='存储控制器驱动卸载加载测试')throw Error('Wrong target');\nconst changes="+json.dumps(changes,ensure_ascii=False)+";\n"+s[b:]
s=s.replace("range:'G32:H33'","range:'G14:H14'");(p/'update.mjs').write_text(s,encoding='utf-8')
s=(src/'apply_preserving.py').read_text(encoding='utf-8').replace("{'G32','H32','G33','H33'}","{'G14','H14'}").replace("assert changes['G32']==changes['G33']=='P'","assert changes['G14']=='P'").replace('for r in [32,33,34]','for r in [14]').replace("'更新条目':2","'更新条目':1")
(p/'apply_preserving.py').write_text(s,encoding='utf-8')
s=(src/'verify.mjs').read_text(encoding='utf-8');s=s.replace("if(s.getRange('G32:G34').values.map(x=>x[0]).join(',')!=='P,P,P')throw Error('Wrong statuses');","if(s.getRange('G14').values[0][0]!=='P')throw Error('Wrong status');")
s=s.replace("range:'G32:H33'","range:'G14:H14'").replace('ORIGINAL_WORKBOOK_VERIFIED=4/4; G32:G34=P,P,P','ORIGINAL_WORKBOOK_VERIFIED=2/2; G14=P')
(p/'verify.mjs').write_text(s,encoding='utf-8')
