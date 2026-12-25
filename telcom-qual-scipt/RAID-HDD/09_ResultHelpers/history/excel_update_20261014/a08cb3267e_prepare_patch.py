from pathlib import Path
import json,shutil,zipfile,xml.etree.ElementTree as E
work=Path(__file__).parent
path=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx')
backup=path.with_name(path.stem+'.bak.20261014_ExcelUpdate.xlsx')
if not backup.exists():shutil.copy2(path,backup)
patch={
'F10':r'4、存储控制器FW升降级测试\FW升级测试','G10':'P','H10':'3/3 upgrades PASS, 2026-10-13.\n2.6.0.23 to 2.7.0.22. OS/IPMI SEL checks PASS.',
'F11':r'4、存储控制器FW升降级测试\FW降级测试','G11':'P','H11':'3/3 downgrades PASS, 2026-10-13.\n2.7.0.22 to 2.6.0.23. OS/IPMI SEL checks PASS.',
'F12':r'5、存硬盘FW升降级测试\同版本刷新验证','H12':'Pending: actual upgrades 0/3.\nLVGAWHA2 same-version reflash PASS.\nSame-version reflash is not an upgrade.',
'F13':r'5、存硬盘FW升降级测试\同版本刷新验证','H13':'Pending: actual downgrades 0/3.\nLVGAWHA2 same-version reflash PASS.\nSame-version reflash is not a downgrade.',
'F14':r'6、驱动测试\存储控制器驱动卸载加载测试','G14':'F','H14':'Unload/load functions PASS.\nLog criterion FAIL: 4 Synchronize Cache(10) failed / DID_NO_CONNECT events during unload. Driver restored.',
'F15':r'7、存储控制器管理软件测试\存储控制器管理软件安装','G15':'P','H15':'Existing installation verified.\nps3cli 2.9.0.13 executable, help and queries PASS.',
'F16':r'7、存储控制器管理软件测试\存储控制器信息检查','G16':'P','H16':'3260-10i 4G, FW 2.7.0.22, ps3stor 2.9.0.13. Identity and PCI mapping verified.',
'F17':r'7、存储控制器管理软件测试\存储控制器管理工具常用命令测试','G17':'P','H17':'Accepted OS command scope PASS.\nRAID0/1/5/10/50, UG/JBOD/GHS, locate, erase and patrol commands.\nFormer JBOD erase: prepare UGood first. SEL entries captured.\nPending: Online/Offline pair, JBOD patrol and actual locate lights.\nSlot6 full erase running; RAID1 restoration pending.'}
(work/'patches.json').write_text(json.dumps(patch,ensure_ascii=False,indent=2),encoding='utf-8')
print('BACKUP_SAVED; PATCH_CELLS='+str(len(patch)))