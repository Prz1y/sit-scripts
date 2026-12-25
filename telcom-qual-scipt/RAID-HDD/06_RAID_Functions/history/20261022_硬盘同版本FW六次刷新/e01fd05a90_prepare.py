from pathlib import Path
p=Path('outputs/20261022_硬盘同版本FW六次刷新')
s=Path('outputs/20261022_驱动卸载加载复测/fetch.py').read_text(encoding='utf-8').replace('driver_reload_20261022_run2','disk_fw_same_20261022');(p/'fetch.py').write_text(s,encoding='utf-8')
