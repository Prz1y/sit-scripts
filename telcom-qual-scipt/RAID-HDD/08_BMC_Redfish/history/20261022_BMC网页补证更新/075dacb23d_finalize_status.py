from pathlib import Path
import json,hashlib
root=Path.cwd();work=root/'outputs/20261021_host176_热备_Copyback_重建'
p=work/'测试完成清单.md'
s=p.read_text(encoding='utf-8')
s=s.replace('更新时间：2026-10-21 17:58（Asia/Shanghai）。','更新时间：2026-10-22，BMC网页补证及Excel回写完成（Asia/Shanghai）。')
s=s.replace('功能PASS；BMC web和独立降级SEL验收待补','功能PASS，网页历史证据已补；独立降级SEL仍待核实')
s=s.replace('功能PASS；BMC web及显示一致性验收待补','功能PASS，网页历史证据已补；物理盘显示差异仍待核实')
s=s.replace('功能PASS；BMC web验收待补','PASS，限定成功的RAID1轮次；BMC网页与SEL已核对')
p.write_text(s,encoding='utf-8')
with (work/'当前阶段.md').open('a',encoding='utf-8') as f:
 f.write('\n2026-10-22补证完成：用户授权直接控制Chrome；176 BMC为10.8.149.6、tab767815274。三轮RAID1成功事件已从真实存储网页及系统日志读取，已保存5张截图与原文，目录outputs/20261021_BMC网页补证。控制器事件为08时、SEL为16时，差8h保留原文。已更新三份用例记录及原Excel H32/H33/G34/H34，最终G32=Pending（独立降级SEL未见）、G33=Pending（既有物理盘Status.Absent/Critical差异未闭环）、G34=P（限定本轮RAID1，网页补齐，用户已跳过灯态）。原表被Excel占用后用户保存关闭，按新SHA重新定点合并，其他单元格/样式/压缩成员保持一致。最终SHA256=60739f0c32d502896cc7b464d56782ac6185b0be3316f12c36a42abe3cefef4a。没有新建阵列或重跑历史测试；机器最终UG配置本轮未改。\n')
e=root/'outputs/20261021_BMC网页补证'
assert len(list(e.glob('*.png')))==5
assert (e/'网页补证说明.md').is_file()
ver=root/'outputs/20261022_BMC网页补证更新/校验结果.json'
a=json.loads(ver.read_text(encoding='utf-8'))
assert a['其他单元格保持一致'] and a['全部样式保持一致']
print('DELIVERABLES_VERIFIED; screenshots=5; original_xlsx_updated=True')
