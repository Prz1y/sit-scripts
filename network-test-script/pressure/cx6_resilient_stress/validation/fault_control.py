"""Validation only: make status transport unavailable without touching data links."""

import json
import os
import pathlib
import runpy
import sys
import time

PACKAGE=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(PACKAGE))
from lib.transport import Endpoint, TransportUnavailable

original=Endpoint.call
outage_end=None
triggered=False
evidence=pathlib.Path(os.environ['CX6_FAULT_EVIDENCE'])


def injected(self,action,req,timeout=90):
    global outage_end,triggered
    if not self.host.get('local') and action=='traffic.status':
        if outage_end is not None and time.monotonic()<outage_end:
            raise TransportUnavailable('VALIDATION: controlled status-channel outage')
        result=original(self,action,req,timeout)
        if not triggered and any(j.get('current_gbps') is not None for j in result.get('jobs',[])):
            triggered=True
            seconds=float(os.environ.get('CX6_FAULT_SECONDS','95'))
            outage_end=time.monotonic()+seconds
            evidence.write_text(json.dumps(dict(kind='controlled_transport_fault',duration_seconds=seconds,
                triggered_epoch=time.time(),run_dir=req['run_dir'],
                original_jobs=[{k:j.get(k) for k in ['id','pid','measured_seconds','current_gbps']} for j in result['jobs']]),indent=2)+'\n')
            raise TransportUnavailable('VALIDATION: starting controlled status-channel outage')
        return result
    return original(self,action,req,timeout)


Endpoint.call=injected
sys.argv[0]=str(PACKAGE/'controller.py')
runpy.run_path(str(PACKAGE/'controller.py'),run_name='__main__')
