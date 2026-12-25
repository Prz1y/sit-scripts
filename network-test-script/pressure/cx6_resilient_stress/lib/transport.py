"""SSH multiplexing and explicit transport failures; agent errors remain errors."""
import concurrent.futures,json,os,pathlib,shlex,subprocess,time


class TransportUnavailable(RuntimeError):
    pass


class Endpoint:
    def __init__(self,host,package):
        self.host=host
        self.package=package

    def call(self,action,req,timeout=90):
        remote_host=not self.host.get('local')
        agent=['python3',self.package+'/remote_agent.py',action]
        env=os.environ.copy()
        argv=agent
        if remote_host:
            sockets=pathlib.Path('/dev/shm/nic_stress_suite/ssh_mux')
            sockets.mkdir(mode=0o700,parents=True,exist_ok=True)
            argv=['ssh','-o','BatchMode=yes','-o','ConnectTimeout=12',
                  '-o','ConnectionAttempts=1','-o','StrictHostKeyChecking=accept-new',
                  '-o','ControlMaster=auto','-o','ControlPersist=600',
                  '-o','ControlPath='+str(sockets/'cm_%C'),
                  '-o','ServerAliveInterval=15','-o','ServerAliveCountMax=3',
                  '-p',str(self.host.get('port',22)),
                  self.host.get('user','root')+'@'+self.host['address'],
                  ' '.join(shlex.quote(s) for s in agent)]
            if env.get('PEER_PASS'):
                argv[argv.index('BatchMode=yes')]='BatchMode=no'
                argv=['sshpass','-e']+argv
                env['SSHPASS']=env['PEER_PASS']
        # Retrying read-only calls is safe even if a reply was lost after execution.
        readonly=action in ('traffic.status','monitoring.status','inventory.collect','monitoring.snapshot','common.archive')
        for attempt in range(3):
            try:
                p=subprocess.run(argv,input=json.dumps(req),stdout=subprocess.PIPE,stderr=subprocess.PIPE,
                                 encoding='utf-8',errors='replace',timeout=timeout,env=env)
            except subprocess.TimeoutExpired as exc:
                if not remote_host:raise
                failure='SSH timeout during '+action
                retryable=readonly
            else:
                if remote_host and p.returncode==255:
                    failure='SSH unavailable during '+action+': '+p.stderr[-1500:]
                    # A failed handshake happens before a mutating agent can execute.
                    retryable=readonly or any(s in p.stderr for s in ('kex_exchange_identification','Connection refused','Connection timed out','No route to host'))
                else:
                    try:result=json.loads(p.stdout)
                    except ValueError:
                        if remote_host and p.returncode:
                            failure='SSH reply unavailable during '+action+': '+p.stderr[-1500:]
                            retryable=readonly
                        else:raise RuntimeError('Agent JSON error: '+p.stderr[-1500:]+' '+p.stdout[-1500:])
                    else:
                        if p.returncode or result.get('status')=='ERROR':raise RuntimeError(result)
                        return result
            if not retryable or attempt==2:raise TransportUnavailable(failure)
            time.sleep(1+attempt)


def parallel(endpoints,action,requests,timeout=90):
    with concurrent.futures.ThreadPoolExecutor(len(endpoints)) as ex:
        fs={role:ex.submit(ep.call,action,requests[role],timeout) for role,ep in endpoints.items()}
        return {role:f.result() for role,f in fs.items()}
