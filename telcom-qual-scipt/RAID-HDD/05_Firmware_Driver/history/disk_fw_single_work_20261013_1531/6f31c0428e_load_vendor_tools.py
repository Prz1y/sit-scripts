import importlib.util,sys,json,hashlib
from pathlib import Path
sys.argv=['remote_execute_hdparm.py','vendor_tools']
p=Path(__file__).with_name('remote_execute_hdparm.py');spec=importlib.util.spec_from_file_location('transport',p);t=importlib.util.module_from_spec(spec);spec.loader.exec_module(t)
base='/root/diskfw_vendor_package_20261013_1523'
source=Path(__file__).parent.parent/'工具包'/'Paris-CP_512E_SATA_PPGAWD07'
t.call('mkdir '+base)
for name in ('hdparm-9.54-4.el8.x86_64.rpm','Arcconf-4.07-25335.x86_64.rpm','storcli-007.2105.0000.0000-1.noarch.rpm'):
 raw=(source/name).read_bytes();t.call('cat > '+base+'/'+name,raw)
 print(name+' SHA256='+hashlib.sha256(raw).hexdigest())
script=Path(__file__).with_name('extract_vendor_tools.sh').read_bytes().replace(b'\r',b'')
t.call('cat > '+base+'/extract_vendor_tools.sh',script)
output=t.call('bash -n '+base+'/extract_vendor_tools.sh && bash '+base+'/extract_vendor_tools.sh',timeout=120)
(Path(__file__).parent.parent/'预检查'/'vendor_tool_extraction_and_detection.txt').write_bytes(output)
print(output.decode(errors='replace'))