import paramiko, pathlib, datetime, sys, re, json
from PIL import Image, ImageDraw, ImageFont

password = globals()['AUTH']
idx=int(sys.argv[1]); mode=sys.argv[2]; ses=int(sys.argv[3]); tag=sys.argv[4]
base=pathlib.Path.cwd()/'6.4T'; case=next((base/'01_功能性测试').rglob('R091_*'))
evid=base/'_整理记录'/'R091_R116预检_20261027_103526'/tag; evid.mkdir(exist_ok=False)
sns=['100301028269100003','100301028269100004','100301028269100001','100301028269100002']; bdfs=['0000:6d:00.0','0000:6e:00.0','0000:a9:00.0','0000:aa:00.0']
c=paramiko.SSHClient();c.set_missing_host_key_policy(paramiko.AutoAddPolicy());c.connect('10.8.149.134',username='root',password=password,timeout=8,allow_agent=False,look_for_keys=False)
def capture(cmd,name,timeout=30):
    _,o,e=c.exec_command(cmd,timeout=timeout);out=o.read();err=e.read();rc=o.channel.recv_exit_status()
    (evid/(name+'_stdout.log')).write_bytes(out);(evid/(name+'_stderr.log')).write_bytes(err)
    (evid/(name+'_exit.txt')).write_text('command: '+cmd+'\nexit_code: '+str(rc)+'\nlocal_time: '+datetime.datetime.now().astimezone().isoformat(timespec='seconds')+'\n',encoding='utf8')
    return out.decode(errors='replace'),err.decode(errors='replace'),rc
def must(cmd,name):
    o,e,r=capture(cmd,name)
    if r or e: raise RuntimeError(name+' rc='+str(r)+' stderr='+repr(e))
    return o
try:
    state=must("for i in 0 1 2 3; do p=/sys/class/nvme/nvme$i; printf 'nvme%s|' $i; tr -d ' \\n' < $p/serial; printf '|'; tr -d '\\n' < $p/state; printf '|'; basename $(readlink -f $p/device) | tr -d '\\n'; printf '|'; test -b /dev/nvme$i'n1' && echo present || echo absent; done",'mapping')
    expected=['nvme%d|%s|live|%s|present'%(j,sns[j],bdfs[j]) for j in range(4)]
    if state.splitlines()!=expected: raise RuntimeError('identity mismatch '+repr(state))
    subs=must('nvme list-subsys','subsystems')
    if len(re.findall(r'nvme-subsys\d+ - NQN=',subs))!=4 or any(('nvme%d pcie %s live'%(j,bdfs[j])) not in subs for j in range(4)):raise RuntimeError('subsystem mapping mismatch')
    for j in range(4):
        ctrl=must('nvme id-ctrl /dev/nvme%d'%j,'ctrl%d'%j)
        if not re.search(r'^fna\s*:\s*0x2\s*$',ctrl,re.M) or not re.search(r'^oacs\s*:\s*0x2be\s*$',ctrl,re.M): raise RuntimeError('FNA or OACS changed')
        ns=must('nvme list-ns /dev/nvme%d -a'%j,'ns%d'%j)
        if not re.fullmatch(r'\s*\[\s*0\]:0x1\s*',ns):raise RuntimeError('allocated namespaces changed '+repr(ns))
        nsid=must('nvme id-ns /dev/nvme%dn1'%j,'idns%d'%j)
        if not re.search(r'^flbas\s*:\s*0\s*$',nsid,re.M) or not re.search(r'^lbaf\s+0\s*:.*lbads:9.*\(in use\)',nsid,re.M):raise RuntimeError('format changed')
    occ=must("lsblk -ln -o NAME,MOUNTPOINTS /dev/nvme0n1 /dev/nvme1n1 /dev/nvme2n1 /dev/nvme3n1; for d in /sys/block/nvme[0-3]n1/holders; do echo HOLDER:$d; ls -A $d; done; fuser -v /dev/nvme[0-3] /dev/nvme[0-3]n1 2>&1; echo FUSER_EXIT:$?",'occupancy')
    wanted=['nvme%dn1'%j for j in range(4)]+['HOLDER:/sys/block/nvme%dn1/holders'%j for j in range(4)]+['FUSER_EXIT:1'];lines=[s.strip() for s in occ.splitlines()]
    if len(lines)!=len(wanted) or set(lines)!=set(wanted):raise RuntimeError('occupied '+repr(occ))
    for cmd,name in [('pvs --noheadings -o pv_name','pvs'),('cat /proc/mdstat','mdstat'),('findmnt -rn -o SOURCE,TARGET','mounts')]:
        o=must(cmd,name)
        if re.search(r'nvme[0-3]',o):raise RuntimeError(name+' references target')
    ps=must("ps -eo pid,ppid,user,stat,args | awk '$2 != 2 && $8 !~ /^\\[/ {print}'",'processes')
    if re.search(r'(?im)^(?!.*awk).*\b(fio|spdk|stress-ng|recordstoreperf)\b',ps):raise RuntimeError('possible running workload')
    command='nvme format /dev/nvme%d%s -s %d'%(idx,(' -n 1' if mode=='namespace' else ''),ses)
    (evid/'status_block.txt').write_text('[目标 Goal] 完成四盘 R91、R116。\n[范围 Scope] 本操作 R91 nvme%d SN %s NSID 1，数据不可恢复已获授权。\n[阶段 Phase] execution\n[基线 Baseline] 操作前重新核对四盘 SN、BDF、namespace、FNA、占用，证据见本目录；%s。\n[产物 Artifacts] 操作前原始记录在本目录。\n[阻塞 Blocker] none。\n[下一步 Next] 执行 %s，随后验证四盘恢复与格式。\n'%(idx,sns[idx],datetime.datetime.now().astimezone().isoformat(timespec='seconds'),command),encoding='utf8')
    out,err,rc=capture(command,'format',timeout=720)
    if rc:raise RuntimeError('format failed rc='+str(rc)+' err='+repr(err))
    after=must('nvme list','after_list')
    for sn in sns:
        if sn not in after:raise RuntimeError('missing disk after format')
    after_state=must("for i in 0 1 2 3; do p=/sys/class/nvme/nvme$i; printf 'nvme%s|' $i; tr -d ' \\n' < $p/serial; printf '|'; tr -d '\\n' < $p/state; printf '|'; basename $(readlink -f $p/device) | tr -d '\\n'; printf '|'; test -b /dev/nvme$i'n1' && echo present || echo absent; done",'after_state')
    if after_state.splitlines()!=expected:raise RuntimeError('post state mismatch')
    ns=must('nvme id-ns /dev/nvme%dn1'%idx,'after_idns')
    if not re.search(r'^flbas\s*:\s*0\s*$',ns,re.M) or not re.search(r'^lbaf\s+0\s*:.*lbads:9.*\(in use\)',ns,re.M):raise RuntimeError('post format mismatch')
    dst=case/'log'/tag;dst.mkdir(parents=True,exist_ok=False)
    import shutil,hashlib
    for f in evid.iterdir():
        if f.is_file():shutil.copy2(f,dst/f.name);assert hashlib.sha256(f.read_bytes()).digest()==hashlib.sha256((dst/f.name).read_bytes()).digest()
    image=case/'截图'/tag;image.mkdir(parents=True,exist_ok=False);font=ImageFont.truetype('C:/Windows/Fonts/consola.ttf',20)
    for name,cmd,txt in [('format',command,err+out),('after_list','nvme list',after)]:
        lines=['[root@localhost ~]# '+cmd]+txt.splitlines();im=Image.new('RGB',(max(800,max(int(font.getlength(x.expandtabs(8))) for x in lines)+48),len(lines)*30+48),'#101010');d=ImageDraw.Draw(im)
        for n,line in enumerate(lines):d.text((24,24+n*30),line.expandtabs(8),font=font,fill='#dddddd')
        im.save(image/(name+'.png'))
    print('SUCCESS',tag,command,'EXIT',rc,'SN',sns[idx])
except Exception as exc:
    print('STOP',tag,type(exc).__name__,str(exc));(evid/'STOP.txt').write_text(type(exc).__name__+': '+str(exc),encoding='utf8')
finally:c.close()
