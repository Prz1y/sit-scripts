from pathlib import Path
p=Path('outputs/20261021_host176_热备_Copyback_重建/driver_reload_20261022.sh')
s=p.read_text();a=s.index('for op in bgi init cc;do');b=s.index('ps3cli /call show all >',a)
s=s[:a]+s[b:];s=s.replace('base=/root/raid10i_spare_rebuild_20261021/driver_reload_20261022','base=/root/raid10i_spare_rebuild_20261021/driver_reload_20261022_run1')
p.write_text(s,encoding='utf-8',newline='\n')
