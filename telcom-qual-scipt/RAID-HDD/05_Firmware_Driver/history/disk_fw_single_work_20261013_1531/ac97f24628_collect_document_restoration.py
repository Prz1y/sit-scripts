import importlib.util,sys
from pathlib import Path
sys.argv=['remote_execute_hdparm.py','collect_restoration']
p=Path(__file__).with_name('remote_execute_hdparm.py')
spec=importlib.util.spec_from_file_location('transport',p);module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
module.call('if tmux has-session -t disk_fw_hdparm_20261013 2>/dev/null; then exit 20; fi')
raw=module.call('tar -C /root/disk_fw_document_20261013_1513 -czf - .',timeout=120)
out=Path(__file__).parent.parent/'预检查'/'document_preparation_restoration.tar.gz';out.write_bytes(raw)
print('RESTORATION_ARCHIVE_BYTES='+str(len(raw)))