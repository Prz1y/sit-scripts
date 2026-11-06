import paramiko, pathlib, datetime, sys, re, json
from PIL import Image, ImageDraw, ImageFont

password = globals()['AUTH']
idx=int(sys.argv[1]); mode=sys.argv[2]; ses=int(sys.argv[3]); tag=sys.argv[4]
base=pathlib.Path.cwd()/'6.4T'; case=next((base/'01_功能性测试').rglob('R116_*'))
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

    import shlex, hashlib, time, shutil
    pattern=bytes((j*37+11)%256 for j in range(4096)); device='/dev/nvme%dn1'%idx; offset=2048*512
    readcmd='dd if='+device+' bs=512 skip=2048 count=8 status=none'
    if mode=='seed':
        writepy="import os; p=bytes((i*37+11)%%256 for i in range(4096)); f=os.open(%r,os.O_WRONLY); os.lseek(f,%d,0); n=os.write(f,p); os.fsync(f); os.close(f); print('bytes_written:',n)"%(device,offset)
        command='python3 -c '+shlex.quote(writepy)
        (evid/'status_block.txt').write_text('[目标 Goal] R116 预埋并验证擦除。\n[范围 Scope] '+device+' SN '+sns[idx]+' NSID 1，LBA 2048-2055。\n[阶段 Phase] execution\n[基线 Baseline] 四盘映射、FNA及占用刚复核，见本目录。\n[产物 Artifacts] R91记录已保留。\n[阻塞 Blocker] none。\n[下一步 Next] 执行 '+command+' 并读回。\n',encoding='utf8')
        o,e,r=capture(command,'seed_write');
        if r or e or 'bytes_written: 4096' not in o:raise RuntimeError('seed write failed '+repr((o,e,r)))
        o,e,r=capture(readcmd,'seed_read');data=(evid/'seed_read_stdout.log').read_bytes()
        if r or e or data!=pattern:raise RuntimeError('seed readback mismatch')
        print('SEED_OK',idx,'SN',sns[idx],'range LBA 2048-2055','sha256',hashlib.sha256(data).hexdigest())
    elif mode=='erase':
        o,e,r=capture(readcmd,'before_read');data=(evid/'before_read_stdout.log').read_bytes()
        if r or e or data!=pattern:raise RuntimeError('seed pre-erase mismatch')
        command='nvme format '+device+' -s 1'
        (evid/'status_block.txt').write_text('[目标 Goal] R116 验证预埋数据擦除。\n[范围 Scope] '+device+' SN '+sns[idx]+' NSID 1；擦除作用范围所在子系统的全部namespace，已核实仅 NSID 1。\n[阶段 Phase] execution\n[基线 Baseline] 四盘映射、FNA及占用刚复核，预埋 LBA 2048-2055 已读回匹配。\n[产物 Artifacts] 预埋及本次门禁原始数据保留。\n[阻塞 Blocker] none。\n[下一步 Next] 执行 '+command+' 测量时间并读取预埋区域。\n',encoding='utf8')
        py="import subprocess,sys,time; p=subprocess.Popen(%r,stdout=subprocess.PIPE,stderr=subprocess.PIPE); a=bytearray(); start=None; total=time.monotonic();\nwhile True:\n l=p.stderr.readline()\n if not l: break\n a.extend(l)\n if b'Sending format operation' in l: start=time.monotonic()\no=p.stdout.read(); rc=p.wait(); end=time.monotonic(); sys.stdout.buffer.write(o); sys.stderr.buffer.write(a); sys.stderr.write('\\nTIMING_MARKER start_seen=%%s command_seconds=%%.6f total_seconds=%%.6f\\n' %% (start is not None, end-start if start is not None else -1, end-total)); sys.exit(rc)"%(['nvme','format',device,'-s','1'],)
        wrapped='python3 -c '+shlex.quote(py);out,err,rc=capture(wrapped,'secure_erase',timeout=720)
        m=re.search(r'TIMING_MARKER start_seen=(True|False) command_seconds=([0-9.-]+) total_seconds=([0-9.]+)',err)
        if rc or not m or m.group(1)!='True':raise RuntimeError('format failed or timing unavailable rc=%s stderr=%r'%(rc,err))
        seconds=float(m.group(2)); after=must('nvme list','after_list')
        if any(sn not in after for sn in sns):raise RuntimeError('post erase device missing')
        state2=must("for i in 0 1 2 3; do p=/sys/class/nvme/nvme$i; printf 'nvme%s|' $i; tr -d ' \\n' < $p/serial; printf '|'; tr -d '\\n' < $p/state; printf '|'; basename $(readlink -f $p/device) | tr -d '\\n'; printf '|'; test -b /dev/nvme$i'n1' && echo present || echo absent; done",'after_state')
        if state2.splitlines()!=expected:raise RuntimeError('post erase mapping mismatch')
        o,e,r=capture(readcmd,'after_read');data=(evid/'after_read_stdout.log').read_bytes();zeros=data==bytes(4096)
        print('ERASE_RESULT',idx,'SN',sns[idx],'rc',rc,'seconds',seconds,'bytes',len(data),'all_zero',zeros,'read_rc',r)
        if r or e or not zeros or seconds>600:raise RuntimeError('R116 criterion failed or insufficient evidence')
        dst=case/'log'/tag;dst.mkdir(parents=True,exist_ok=False)
        for f in evid.iterdir():
            if f.is_file():shutil.copy2(f,dst/f.name);assert hashlib.sha256(f.read_bytes()).digest()==hashlib.sha256((dst/f.name).read_bytes()).digest()
        imgdir=case/'截图'/tag;imgdir.mkdir(parents=True,exist_ok=False);font=ImageFont.truetype('C:/Windows/Fonts/consola.ttf',20)
        rawerr=err.split('TIMING_MARKER')[0];lines=['[root@localhost ~]# '+command]+(rawerr+out).splitlines();im=Image.new('RGB',(max(900,max(int(font.getlength(x.expandtabs(8))) for x in lines)+48),len(lines)*30+48),'#101010');d=ImageDraw.Draw(im)
        for n,line in enumerate(lines):d.text((24,24+n*30),line.expandtabs(8),font=font,fill='#dddddd')
        im.save(imgdir/'format.png');print('ERASE_PASS',idx)
except Exception as exc:
    print('STOP',tag,type(exc).__name__,str(exc));(evid/'STOP.txt').write_text(type(exc).__name__+': '+str(exc),encoding='utf8')
finally:c.close()
