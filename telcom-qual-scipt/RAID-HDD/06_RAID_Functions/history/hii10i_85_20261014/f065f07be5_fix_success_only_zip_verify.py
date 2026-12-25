from pathlib import Path
p=Path(__file__).parent/'build_success_only_delivery.py'
s=p.read_text(encoding='utf-8').replace('import hashlib,json,re,shutil,zipfile','import hashlib,json,re,shutil,zipfile,sys')
a=s.index('outputs=[]');b=s.index('counts=[]',a)
body=s[a:b]
selected="outputs=[case/'创建RAID功能测试'/'20261014_host85_OS',case/'删除RAID功能测试'/'20261014_host85_OS',case/'硬盘定位功能、状态设置功能测试'/'20261014_host85_OS',case/'重建RAID功能测试'/'20261014_host85_热备重测',case/'现场恢复'/'20261014_host85_OS']\n"
s=s[:a]+"if '--finalize' not in sys.argv:\n"+''.join(' '+line+'\n' for line in body.splitlines())+'else:\n '+selected+s[b:]
s=s.replace("if p.is_file()}\n (target/'sha256.json')", "if p.is_file() and p != target/'sha256.json'}\n (target/'sha256.json')")
s=s.replace('z.read(name)',"z.read(name.replace('\\\\','/'))")
p.write_text(s,encoding='utf-8')