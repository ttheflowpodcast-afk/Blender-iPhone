"""Offline MCP stdio, read-only. Use an explicitly selected metadata snapshot."""
import json,sys
from pathlib import Path
from uuid import uuid4

NO_ARGS={'type':'object','properties':{},'additionalProperties':False}
TOOLS=[dict(name='scene.inspect',description='Inspect approved scene metadata',inputSchema=NO_ARGS),
       dict(name='object.list',description='List object names in the approved snapshot',inputSchema=NO_ARGS)]
AR='ضع كاميرا على بعد مترين من المكعب ووجّهها نحوه واعرض معاينة'
def propose(text,objects):
    if text!=AR or 'Cube' not in objects:
        raise ValueError('Unknown request or object')
    return [dict(op='select',name='Cube'),dict(op='camera',meters=2),dict(op='preview')]

def handle(msg,scene):
    if 'id' not in msg:
        return
    reply={'jsonrpc':'2.0','id':msg['id']}
    method=msg.get('method')
    params=msg.get('params',{})
    if method=='initialize':
        result=dict(protocolVersion='2025-11-25',capabilities={'tools':{}},
                    serverInfo=dict(name='studio-snapshot',version='0.1.0'))
    elif method=='ping':
        result={}
    elif method=='tools/list':
        result={'tools':TOOLS}
    elif method=='tools/call' and params.get('name') in {t['name'] for t in TOOLS} and params.get('arguments',{})=={}:
        data=scene if params['name']=='scene.inspect' else {'objects':scene['objects']}
        result={'content':[dict(type='text',text=json.dumps(data,ensure_ascii=False))]}
    else:
        return dict(reply,error=dict(code=-32601,message='Unavailable in read-only session'))
    return dict(reply,result=result)

def load(path):
    if path.stat().st_size>131072:
        raise ValueError('Snapshot too large')
    obj=json.loads(path.read_text())
    names=obj['objects']
    if type(names)!=list or len(names)>256 or any(type(n)!=str or len(n)>256 or '/' in n or '\\' in n for n in names):
        raise ValueError('Invalid name list')
    return dict(objects=names,frame=int(obj['frame']),revision=uuid4().hex)

if __name__=='__main__':
    scene=load(Path(sys.argv[1]))
    for line in sys.stdin:
        try:
            msg=json.loads(line)
            response=handle(msg,scene)
        except (ValueError,TypeError,AttributeError):
            response=dict(jsonrpc='2.0',id=None,error=dict(code=-32700,message='Invalid request'))
        if response is not None:
            print(json.dumps(response),flush=True)
