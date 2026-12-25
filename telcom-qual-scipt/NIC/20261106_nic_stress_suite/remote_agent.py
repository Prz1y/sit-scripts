#!/usr/bin/env python3
import json,sys,traceback
from lib import common

def dispatch(action,req):
    module,name=action.split('.',1)
    if module=='common':target=common
    else:
        import importlib
        if module not in ('inventory','affinity','bonding','traffic','monitoring','tuning','ipv6'):raise ValueError('Unknown action')
        target=importlib.import_module('lib.'+module)
    if name.startswith('_'):raise ValueError('Private action')
    return getattr(target,name)(req)

if __name__=='__main__':
    try:print(json.dumps(dispatch(sys.argv[1],json.load(sys.stdin)),ensure_ascii=False))
    except Exception as e:
        print(json.dumps({'status':'ERROR','error':str(e),'type':type(e).__name__,'traceback':traceback.format_exc()},ensure_ascii=False));sys.exit(1)
