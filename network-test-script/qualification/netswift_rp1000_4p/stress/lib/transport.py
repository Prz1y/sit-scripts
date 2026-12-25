import concurrent.futures,json,os,pathlib,shlex,subprocess,sys

class Endpoint:
    def __init__(self,host,package):self.host=host;self.package=package
    def call(self,action,req,timeout=90):
        argv=['python3',self.package+'/remote_agent.py',action]
        if not self.host.get('local'):
            remote=' '.join(shlex.quote(s) for s in argv)
            argv=['ssh','-o','BatchMode=yes','-o','ConnectTimeout=12','-o','StrictHostKeyChecking=accept-new','-p',str(self.host.get('port',22)),self.host.get('user','root')+'@'+self.host['address'],remote]
            env=os.environ.copy()
            if os.environ.get('PEER_PASS'):
                argv[argv.index('BatchMode=yes')]='BatchMode=no';argv=['sshpass','-e']+argv;env['SSHPASS']=env['PEER_PASS']
        else:env=os.environ.copy()
        p=subprocess.run(argv,input=json.dumps(req),stdout=subprocess.PIPE,stderr=subprocess.PIPE,encoding='utf-8',errors='replace',timeout=timeout,env=env)
        try:r=json.loads(p.stdout)
        except ValueError:raise RuntimeError('Agent transport error: '+p.stderr[-1500:]+' '+p.stdout[-1500:])
        if p.returncode or r.get('status')=='ERROR':raise RuntimeError(r)
        return r

def parallel(endpoints,action,requests,timeout=90):
    with concurrent.futures.ThreadPoolExecutor(len(endpoints)) as ex:
        fs={role:ex.submit(ep.call,action,requests[role],timeout) for role,ep in endpoints.items()}
        return {role:f.result() for role,f in fs.items()}
