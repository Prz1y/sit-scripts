"""Keep locally timed jobs alive while the management channel reconnects."""
import json,time
from lib.common import now
from lib.transport import TransportUnavailable


def independent_requests(requests,duration):
    # Job supervisors still enforce their own duration and PID/start-time ownership.
    # The lease no longer expires solely because management SSH missed a minute.
    return {role:dict(req,lease_seconds=float(duration)+1800) for role,req in requests.items()}


def poll_observations(runner,requests,base):
    outage=None
    attempts=0
    while True:
        try:
            status=runner.both('traffic.status',{r:dict(q,refresh_lease=True) for r,q in requests.items()})
            monitoring=runner.both('monitoring.status',{r:dict(q,refresh_lease=True) for r,q in requests.items()})
        except TransportUnavailable as exc:
            attempts+=1
            if outage is None:outage=time.monotonic()
            event=dict(time=now(),event='control_unavailable',attempt=attempts,error=str(exc),workload_action='continue_locally')
            with (base/'control_outages.jsonl').open('a') as stream:stream.write(json.dumps(event)+'\n')
            print(now(),'CONTROL_UNAVAILABLE workload continues locally; reconnecting',str(exc)[:300],flush=True)
            time.sleep(float(runner.cfg.get('control_retry_seconds',10)))
            continue
        if outage is not None:
            event=dict(time=now(),event='control_recovered',outage_seconds=time.monotonic()-outage,attempts=attempts)
            with (base/'control_outages.jsonl').open('a') as stream:stream.write(json.dumps(event)+'\n')
            print(now(),'CONTROL_RECOVERED after',round(event['outage_seconds'],1),'seconds; original workers retained',flush=True)
        return status,monitoring


def monitoring_failed(mon,status):
    for value in mon.values():
        if not value.get('ok'):return True
        phase=value.get('state',{}).get('phase')
        if phase in ('COMPLETED','FAILED','INTERRUPTED','LEASE_EXPIRED','ERROR','STOPPED'):
            if phase=='COMPLETED' and status.get('peer',{}).get('phase')=='COMPLETED':continue
            return True
    return False
