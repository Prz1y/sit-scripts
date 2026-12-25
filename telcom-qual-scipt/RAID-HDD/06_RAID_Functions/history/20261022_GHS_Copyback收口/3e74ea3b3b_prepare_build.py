from pathlib import Path
import json
w=Path('outputs/20261022_GHS_Copyback收口')
s=Path('outputs/20261022_BMC网页补证更新/update.mjs').read_text(encoding='utf-8')
changes={'G32':'P','H32':'PASS，限定2026-10-21成功的RAID1轮次。\n热备自动接管并重建完成，约121秒。\nBMC网页36316/36315明确记录RAID降级。\nRAID卡Code163/407同样记录降级。\n按确认口径，以BMC/卡日志替代降级SEL。\n系统日志158/160/161及完成状态一致。\n网页截图及原始日志已留证。', 'G33':'P','H33':'PASS，限定2026-10-21成功的RAID1轮次。\n16:26:05–16:28:05自动回拷完成，120秒。\n目标盘Online，原热备恢复GHS。\n网页36335/36342/36338/36340已核对。\n系统日志164/168/169与CLI相互印证。\nBMC物理盘页面需重启OS后刷新状态。\n按确认口径，旧显示不作为回拷异常。'}
a=s.index('const changes=');b=s.index("if(process.argv.includes('--preview'))",a)
s=s[:a]+'const changes='+json.dumps(changes,ensure_ascii=False,indent=2)+';\n'+s[b:]
s=s.replace("range:'G32:H34'","range:'G32:H33'")
(w/'update.mjs').write_text(s,encoding='utf-8')
s=Path('outputs/20261022_BMC网页补证更新/apply_preserving.py').read_text(encoding='utf-8')
s=s.replace("assert set(changes)=={'H32','H33','G34','H34'}", "assert set(changes)=={'G32','H32','G33','H33'}")
s=s.replace("assert changes['G34']=='P'", "assert changes['G32']==changes['G33']=='P'")
s=s.replace("'更新条目':3","'更新条目':2")
(w/'apply_preserving.py').write_text(s,encoding='utf-8')
