from pathlib import Path
p=Path('outputs/20261021_host176_热备_Copyback_重建/driver_reload_20261022.sh');s=p.read_text().replace('driver_reload_20261022_run1','driver_reload_20261022_run2')
s=s.replace('ps3cli /c1 /vall show all > "$out/vd.txt"','ps3cli /c1 /vall show all > "$out/vd.txt" || grep -q "VD not found" "$out/vd.txt"')
p.write_text(s,encoding='utf-8',newline='\n')
