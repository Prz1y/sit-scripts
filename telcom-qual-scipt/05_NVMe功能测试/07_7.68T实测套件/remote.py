from pathlib import Path
import paramiko,re,sys,shlex
ROOT=Path(__file__).parent
def connect():
    info=Path('D:/working2/9月/zcode work space/machine_info_134_193.md').read_text('utf8')
    password=re.search(r"sshpass -p '([^']+)'",info).group(1)
    c=paramiko.SSHClient();c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    c.connect('10.8.149.193',username='root',password=password,timeout=20)
    return c
if __name__=='__main__':
    c=connect()
    try:
        if sys.argv[1]=='upload':
            local=Path(sys.argv[2]);remote=sys.argv[3]
            s=c.open_sftp()
            with s.open(remote,'wb') as f:f.write(local.read_bytes().replace(b'\r\n',b'\n') if local.suffix in ['.sh','.py'] else local.read_bytes())
            s.close();print('UPLOADED',local.name,remote)
        else:
            command=Path(sys.argv[2]).read_text('utf8') if sys.argv[1]=='file' else sys.argv[2]
            _,o,e=c.exec_command(command,timeout=210)
            out=o.read();err=e.read();rc=o.channel.recv_exit_status()
            if len(sys.argv)>3:
                dest=ROOT/sys.argv[3];dest.write_bytes(out+b'\nSTDERR:\n'+err+b'\nEXIT_CODE='+str(rc).encode())
            print(out.decode('utf8',errors='replace'));print(err.decode('utf8',errors='replace'));print('SSH_COMMAND_RC',rc)
            sys.exit(rc)
    finally:c.close()
