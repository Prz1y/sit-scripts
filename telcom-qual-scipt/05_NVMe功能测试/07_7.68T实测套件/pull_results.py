from pathlib import Path
import sys,json,stat,datetime,shlex
from remote import connect
PROJECT=Path('D:/working2/9月/中国电信天翼云海光JDM项目CTC NVMe硬盘兼容性测试')
TASK=Path(__file__).parent;REMOTE='/root/ctc768_reuse_20261102_1540'
def gettree(sftp,remote,local):
    local.mkdir(parents=True,exist_ok=True)
    for x in sftp.listdir_attr(remote):
        if stat.S_ISDIR(x.st_mode):gettree(sftp,remote+'/'+x.filename,local/x.filename)
        else:sftp.get(remote+'/'+x.filename,str(local/x.filename))
def case_path(r):
    old=next((PROJECT/'6.4T/01_功能性测试').rglob(f'R{r:03d}_*'))
    return PROJECT/'7.68T'/old.relative_to(PROJECT/'6.4T')
if __name__=='__main__':
    c=connect();s=c.open_sftp();outcomes=json.loads((TASK/'outcomes.json').read_text('utf8')) if (TASK/'outcomes.json').exists() else {}
    try:
        for r in map(int,sys.argv[1:]):
            remote=REMOTE+f'/R{r:03d}'
            with s.open(remote+'/result.json') as f:result=json.loads(f.read())
            assert result['result']=='P'
            dest=case_path(r)/'log'/'20261102_reuse_1540'
            gettree(s,remote,dest)
            command='cat '+shlex.quote(remote+'/result.json')
            _,o,e=c.exec_command(command);output=o.read();error=e.read();rc=o.channel.recv_exit_status();assert rc==0
            (dest/'result_display.log').write_bytes((command+'\n').encode()+output+b'\nSTDERR:\n'+error+b'\nEXIT_CODE=0\n')
            outcomes[str(r)]={'result':'P','records':result['records'],'path':str(dest),'command':command,'summary_text':output.decode('utf8')}
            print(f'PULLED R{r:03d}',len(result['records']),'records')
        (TASK/'outcomes.json').write_text(json.dumps(outcomes,ensure_ascii=False,indent=2),encoding='utf8')
    finally:s.close();c.close()
