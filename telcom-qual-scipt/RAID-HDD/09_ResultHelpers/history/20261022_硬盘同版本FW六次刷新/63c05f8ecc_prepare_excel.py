from pathlib import Path
import json
p=Path('outputs/20261022_硬盘同版本FW六次刷新');src=Path('outputs/20261022_驱动卸载加载复测')
common='2026-10-22，176；65:6 / 66JP6XEL。\nLVGAWHA2 → LVGAWHA2，ps3cli mode=7。\n系统及BMC/SEL无新增相关报错。\nSMART相关错误计数未增加，盘状态正常。'
changes={'G12':'P','H12':'PASS，按同版本刷新口径完成3/3。\n'+common,'G13':'P','H13':'PASS，按同版本刷新口径完成3/3。\n'+common}
s=(src/'update.mjs').read_text(encoding='utf-8');a=s.index('if(s.getRange(');b=s.index('if(process.argv',a)
s=s[:a]+"if(s.getRange('C12').values[0][0]!=='FW升级测试'||s.getRange('C13').values[0][0]!=='FW降级测试')throw Error('Wrong targets');\nconst changes="+json.dumps(changes,ensure_ascii=False)+";\n"+s[b:]
s=s.replace("range:'G14:H14'","range:'G12:H13'");(p/'update.mjs').write_text(s,encoding='utf-8')
s=(src/'apply_preserving.py').read_text(encoding='utf-8').replace("{'G14','H14'}","{'G12','H12','G13','H13'}").replace("assert changes['G14']=='P'","assert changes['G12']==changes['G13']=='P'").replace('for r in [14]','for r in [12,13]').replace("'更新条目':1","'更新条目':2")
(p/'apply_preserving.py').write_text(s,encoding='utf-8')
s=(src/'verify.mjs').read_text(encoding='utf-8').replace("if(s.getRange('G14').values[0][0]!=='P')throw Error('Wrong status');","if(s.getRange('G12:G13').values.map(x=>x[0]).join(',')!=='P,P')throw Error('Wrong statuses');").replace("range:'G14:H14'","range:'G12:H13'").replace('ORIGINAL_WORKBOOK_VERIFIED=2/2; G14=P','ORIGINAL_WORKBOOK_VERIFIED=4/4; G12:G13=P,P')
(p/'verify.mjs').write_text(s,encoding='utf-8')
