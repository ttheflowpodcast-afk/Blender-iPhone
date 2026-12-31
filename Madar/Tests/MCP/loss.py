"""Disconnect a TLS client after submitting a create, then reconcile before retrying."""
from client import *
def rpc(name,**kwargs):
    return dict(jsonrpc='2.0',id=42,method='tools/call',params=dict(name='madar_'+name,arguments=kwargs,_meta={
        'io.modelcontextprotocol/protocolVersion':'2026-07-28','io.modelcontextprotocol/clientCapabilities':{}}))
def data(reply):
    assert not reply['result']['isError'],reply
    return reply['result']['structuredContent']
send=runpy.run_path(str(BRIDGE))['send']
with fixture() as (cfg,_):
    first=data(send(cfg,rpc('scene_get')))
    op=secrets.token_hex(16)
    create=rpc('object_create',target=first['target'],operationID=op,kind='cube')
    from urllib.parse import urlsplit
    import http.client
    address=urlsplit(cfg['endpoint'])
    conn=http.client.HTTPSConnection(address.hostname,address.port,context=ssl.create_default_context(cadata=cfg['ca']))
    conn.request('POST','/mcp',body=json.dumps(create).encode(),headers={'Content-Type':'application/json','Authorization':'Bearer '+cfg['token']})
    conn.close()
    for _ in range(30):
        time.sleep(.1)
        state=data(send(cfg,rpc('operation_status',operationID=op)))['state']
        if state=='complete':break
    assert state=='complete'
    assert data(send(cfg,create))['count']==first['count']+1
    assert data(send(cfg,rpc('scene_get')))['count']==first['count']+1
    assert data(forward(rpc('operation_status',operationID=op),client='other'))['state']=='unknown'
    print('TLS_DISCONNECT_CREATE_ONCE_OWNER_PASS',flush=True)
    last=data(send(cfg,rpc('scene_get')))
    change=rpc('light_set',target=last['target'],operationID=secrets.token_hex(12),kind='AREA',watts=100)
    ticket=call(op='gateway',client='test',message=change)['ticket']
    assert 'file' in call(op='new',discard=True)
    reply=call(op='gateway',client='test',message=change,ticket=ticket)
    assert json.loads(reply['rpc'])['result']['isError']
    assert data(forward(rpc('operation_status',operationID=op)))['state']=='unknown'
    print('SWITCH_PROJECT_REJECT_PENDING_PASS')
