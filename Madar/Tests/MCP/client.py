"""Only test fixtures issue local consents here. Production consent is always on the phone."""
import asyncio, http.server, httpx, ssl, hashlib, secrets, threading, os, sys, subprocess, time
import json, base64, runpy, io, contextlib
from pathlib import Path
from PIL import Image
from mcp import ClientSession,StdioServerParameters
from mcp.client.stdio import stdio_client
from mcp.client.streamable_http import streamable_http_client
ROOT=Path(__file__).resolve().parents[3]
BRIDGE=ROOT/'Madar/Bridge/madar-mcp-bridge'
home=Path(os.environ['TEST_HOME'])
lock=threading.Lock()
def call(**kw):
    with lock:
        (home/'in.tmp').write_text(json.dumps(kw))
        (home/'in.tmp').rename(home/'input')
        for _ in range(5000):
            if (home/'out').exists():
                output=json.loads((home/'out').read_text())
                (home/'out').unlink()
                return output
            time.sleep(.01)
        raise TimeoutError()
def forward(msg,client='test',allow=True):
    args=dict(op='gateway',client=client,message=msg)
    r=call(**args)
    if 'ticket' in r:
        if not allow: return dict(denied=True)
        r=call(**args,ticket=r['ticket'])
    if 'error' in r: raise ValueError(r)
    if not r.get('rpc'): return None
    body=json.loads(r['rpc'])
    for file in r.get('reviewFiles',[]):
        image=home/'Documents/Madar/Exports/Review'/file
        b=base64.b64encode(image.read_bytes()).decode()
        if msg['method']=='resources/read':body['result']['contents'][0]['blob']=b
        else:body['result']['content'].append(dict(type='image',mimeType='image/png',data=b))
    return body
class TestServer(http.server.BaseHTTPRequestHandler):
    def handle(self):
        try: super().handle()
        except (BrokenPipeError, ConnectionResetError): pass # expected disconnect on rejected peer pin
    def log_message(self,*a): pass
    def do_GET(self):self.send_error(405)
    do_DELETE=do_GET
    def do_POST(self):
        auth=self.headers.get('Authorization')
        if self.path!='/mcp' or self.headers.get('Origin') or self.headers['Host']!=f'127.0.0.1:{self.server.server_port}':
            return self.send_error(403)
        if auth!='Bearer '+self.server.key:return self.send_error(401)
        length=int(self.headers.get('Content-Length',-1))
        if not 0<length<=262144:return self.send_error(413)
        msg=json.loads(self.rfile.read(length))
        reply=forward(msg)
        data=json.dumps(reply).encode() if reply else b''
        self.send_response(200 if reply else 202)
        self.send_header('Content-Length',str(len(data)))
        self.send_header('Content-Type','application/json')
        self.end_headers()
        self.wfile.write(data)
@contextlib.contextmanager
def fixture():
    pem=home/'server.pem'
    key=home/'server.key'
    subprocess.run(['openssl','req','-x509','-newkey','rsa:2048','-nodes','-days','1','-subj','/CN=localhost',
        '-addext','subjectAltName=IP:127.0.0.1','-keyout',key,'-out',pem],check=True,stderr=subprocess.DEVNULL)
    srv=http.server.ThreadingHTTPServer(('127.0.0.1',0),TestServer)
    context=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(pem,key)
    srv.socket=context.wrap_socket(srv.socket,server_side=True)
    srv.key=secrets.token_hex(32)
    cfg=dict(endpoint=f'https://127.0.0.1:{srv.server_port}/mcp',ca=pem.read_text(),expires=time.time()+180,
        fingerprint=hashlib.sha256(ssl.PEM_cert_to_DER_cert(pem.read_text())).hexdigest(),token=srv.key)
    # Private fixture only. The actual Mac bridge never reads credentials from a file.
    stub=home/'test-bridge'
    stub.write_text('#!'+sys.executable+'\nimport runpy\nrunpy.run_path('+repr(str(BRIDGE))+')["stdio"]('+repr(cfg)+')\n')
    stub.chmod(0o700)
    threading.Thread(target=srv.serve_forever,daemon=True).start()
    try: yield cfg,stub
    finally:
        srv.shutdown()
        srv.server_close()
        for p in (key,pem,stub):p.unlink(missing_ok=True)
def image_check(v,filename):
    raw=base64.b64decode(v.data,validate=True)
    pic=Image.open(io.BytesIO(raw))
    pic.load()
    assert pic.width==320 and pic.convert('L').getextrema()[0]<pic.convert('L').getextrema()[1]
    (home/filename).write_bytes(raw)
async def exercise(client):
    await client.initialize()
    tools=await client.list_tools()
    names=[]
    while True:
        names.extend(t.name for t in tools.tools)
        if not tools.nextCursor:break
        tools=await client.list_tools(cursor=tools.nextCursor)
    assert 'madar_preview' in names and 'execute_python' not in names
    resources=await client.list_resources()
    assert len(resources.resources)>=3 and len((await client.list_prompts()).prompts)==6
    assert (await client.get_prompt('motion-ar')).messages
    text=(await client.read_resource('madar://scene')).contents[0].text
    assert 'Documents' not in text and 'mount' not in text
    async def use(tool,args={}):
        result=await client.call_tool('madar_'+tool,args)
        assert not result.isError,(tool,result.content[0])
        return result
    async def state():return (await use('scene_get')).structuredContent
    async def edit(tool,**kw):
        a=dict(target=(await state())['target'],operationID=secrets.token_hex(10),**kw)
        return await use(tool,a)
    first=await state()
    print('MCP_LIST_PASS',len(names),first,flush=True)
    preview=await edit('preview')
    image_check(preview.content[1],'preview.png')
    assert (await use('comfy_capabilities')).structuredContent['externalSubmission'] is False
    workflow=(await use('comfy_workflows')).structuredContent['workflows'][0]
    spec=dict(template='pass',graph=workflow['graph'],asset=preview.structuredContent['previews'][0])
    assert (await use('comfy_validate',spec)).structuredContent['valid']
    other=(await edit('comfy_submit',**spec)).structuredContent['job']
    assert (await edit('comfy_cancel',job=other)).structuredContent['status']=='cancelled'
    job=(await edit('comfy_submit',**spec)).structuredContent['job']
    for _ in range(25):
        await asyncio.sleep(.15)
        if (await use('comfy_status',dict(job=job))).structuredContent['status']=='complete':break
    result=(await use('comfy_results',dict(job=job))).structuredContent
    assert result['sha256']==hashlib.sha256((home/'preview.png').read_bytes()).hexdigest()
    await edit('comfy_apply',job=job,asset=result['asset'])
    await edit('undo')
    print('MCP_STUDIO_PASS_CANCEL_APPLY_UNDO_PASS',flush=True)
    first=await state()
    before=call(op='inspect')['counts']
    a=dict(target=first['target'],operationID=secrets.token_hex(10),kind='POINT',watts=350)
    one=await use('light_set',a)
    two=await use('light_set',a)
    assert one.structuredContent==two.structuredContent and call(op='inspect')['counts'][0]==before[0]+1
    await edit('undo')
    assert call(op='inspect')['counts']==before
    await edit('redo')
    assert call(op='inspect')['counts'][0]==before[0]+1
    await edit('undo')
    print('PREVIEW_LIGHT_UNDO_REDO_DEDUP_PASS',flush=True)
    old=await state()
    steps=[dict(action='warm',amount=380),dict(action='roughness',amount=42),dict(action='dolly',amount=3)]
    plan=await edit('plan_preview',steps=steps)
    assert plan.structuredContent['end']==73 and (await state())['target']==old['target']
    for i,part in enumerate(plan.content[1:]):image_check(part,f'proposal-{i}.png')
    await edit('plan_apply',plan=plan.structuredContent['plan'])
    assert (await state())['count']==old['count']+1
    await edit('undo')
    assert (await state())['count']==old['count']
    await edit('redo')
    assert (await state())['count']==old['count']+1
    await edit('project_save_copy',title='Approved')
    assert (home/'Documents/Madar/Projects/test/Approved.blend').exists()
    print('PLAN_1_73_SAVE_PASS',flush=True)
def modern(cfg):
    send=runpy.run_path(str(BRIDGE))['send']
    def msg(method,**kw):
        return dict(jsonrpc='2.0',id=71,method=method,params=dict(_meta={'io.modelcontextprotocol/protocolVersion':'2026-07-28',
            'io.modelcontextprotocol/clientCapabilities':{}},**kw))
    assert '2026-07-28' in send(cfg,msg('server/discover'))['result']['supportedVersions']
    scene=send(cfg,msg('tools/call',name='madar_scene_get',arguments={}))['result']['structuredContent']
    for args in ({'op':'mount'},{'marker':'abc'}):
        assert send(cfg,msg('tools/call',name='madar_scene_get',arguments=args))['error']['code']==-32602
    assert send(cfg,msg('tools/call',name='execute_python'))['error']['code']==-32602
    body=msg('tools/call',name='madar_light_set',arguments=dict(target=scene['target'],operationID='iamstale1',kind='POINT',watts=2))
    assert forward(body,allow=False)==dict(denied=True)
    ticket=call(op='gateway',client='test',message=body)['ticket']
    call(op='frame',value=2)
    assert json.loads(call(op='gateway',client='test',message=body,ticket=ticket)['rpc'])['result']['isError']
    call(op='frame',value=1)
    for bad in (dict(expires=0),dict(fingerprint='0'*64),dict(token='bad')):
        try:send({**cfg,**bad},msg('server/discover'))
        except (PermissionError,RuntimeError):pass
        else:raise AssertionError()
    print('MODERN_STALE_DENIED_PIN_EXPIRED_PASS',flush=True)
async def run(cfg,stub):
    modern(cfg)
    async with httpx.AsyncClient(verify=ssl.create_default_context(cadata=cfg['ca']),
            headers={'Authorization':'Bearer '+cfg['token']},trust_env=False) as c:
        async with streamable_http_client(cfg['endpoint'],http_client=c) as (read,write,_):
            async with ClientSession(read,write) as client:
                await client.initialize()
                assert not (await client.call_tool('madar_scene_get',{})).isError
                print('SDK_HTTPS_PASS',flush=True)
    async with stdio_client(StdioServerParameters(command=str(stub),args=[])) as (read,write):
        async with ClientSession(read,write) as client: await exercise(client)
if __name__=='__main__':
    with fixture() as (cfg,stub): asyncio.run(run(cfg,stub))
