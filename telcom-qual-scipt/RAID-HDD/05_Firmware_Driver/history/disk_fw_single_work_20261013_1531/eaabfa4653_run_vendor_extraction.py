import importlib.util,sys
from pathlib import Path
sys.argv=['remote_execute_hdparm.py','vendor_extract']
p=Path(__file__).with_name('remote_execute_hdparm.py');s=importlib.util.spec_from_file_location('transport',p);t=importlib.util.module_from_spec(s);s.loader.exec_module(t)
base='/root/diskfw_vendor_package_20261013_1523'
t.call('cat > '+base+'/extract_vendor_tools_retry.sh',Path(__file__).with_name('extract_vendor_tools.sh').read_bytes())
out=t.call('bash -n '+base+'/extract_vendor_tools_retry.sh && bash '+base+'/extract_vendor_tools_retry.sh')
(Path(__file__).parent.parent/'预检查'/'vendor_tool_extraction_and_detection.txt').write_bytes(out)
print(out.decode(errors='replace'))