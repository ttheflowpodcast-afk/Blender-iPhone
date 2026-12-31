from client import *
import shutil
out=Path(sys.argv[1]);out.mkdir(exist_ok=True)
def rpc(tool,**kw):
    r=forward(dict(jsonrpc='2.0',id=3,method='tools/call',params=dict(name='madar_'+tool,arguments=kw,_meta={
        'io.modelcontextprotocol/protocolVersion':'2026-07-28','io.modelcontextprotocol/clientCapabilities':{}})))
    assert 'result' in r and not r['result']['isError'],r.get('error',str(r)[:250])
    return r['result']
def edit(tool,**kw):
    target=rpc('scene_get')['structuredContent']['target']
    return rpc(tool,target=target,operationID=secrets.token_hex(12),**kw)
value=call(op='new',discard=True)
assert 'file' in value,value
edit('casablanca_layout')
d=rpc('timeline_get')['structuredContent']
assert (d['first'],d['last'],d['fps'])==(1,720,24)
assert sorted(x['frame'] for x in d['markers'])==[1,97,193,289,385,529,649]
edit('project_save_copy',title='Casablanca')
src=next((home/'Documents/Madar/Projects').rglob('Casablanca.blend'))
shutil.copyfile(src,out/'Casablanca.blend')
print('CASABLANCA_PASS',d,flush=True)
for f in [*range(1,13),97,193,289,384,385,528,529,649]:
    edit('frame_set',frame=f)
    path=out/('shot-%03d.png'%f)
    path.write_bytes(base64.b64decode(edit('preview')['content'][1]['data']))
    assert Image.open(path).size==(320,180)
    print('CASABLANCA_RENDER_PASS',f,flush=True)

job=edit('render_start',first=1,last=3,width=320,samples=1)['structuredContent']['job']
def step():
    return json.loads(call(op='remoteFrame',job=job,client='test')['rpc'])
assert step()['completed']==[1]
assert rpc('job_status',job=job)['structuredContent']['status']=='queued'
assert edit('job_cancel',job=job)['structuredContent']['status']=='paused'
assert call(op='remoteFrame',job=job,client='other').get('error')=='stale'
assert call(op='remoteFrame',job=job,client='test').get('error')=='busy'
assert edit('job_resume',job=job)['structuredContent']['completed']==[1]
assert step()['completed']==[1,2] and step()['status']=='complete'
path=home/'Documents/Madar/Exports'/job
unchanged=(path/'0000001.png').stat().st_mtime_ns
(path/'0000002.png').unlink()
assert edit('job_resume',job=job)['structuredContent']['completed']==[1,3]
assert step()['status']=='complete'
assert unchanged==(path/'0000001.png').stat().st_mtime_ns
assert rpc('scene_get')['structuredContent']['frame']==649
print('RENDER_OWNER_PAUSE_RESUME_MISSING_ONLY_PASS',flush=True)
