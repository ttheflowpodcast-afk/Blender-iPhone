import ctypes as c,sys,os,json,shutil,time
from pathlib import Path
root=Path.cwd()
sys.path[:0]=[str(root/'build'),str(root)]
import bpy,_phone_studio
from studio import runtime
lib=c.CDLL(_phone_studio.__file__)
lib.studio_send.restype=c.c_uint64
def call(**cmd):
    tid=lib.studio_send(json.dumps(cmd).encode())
    assert tid
    buf=c.create_string_buffer(1048577)
    for _ in range(500):
        runtime.tick()
        if lib.studio_read(tid,buf,len(buf)):
            return json.loads(buf.value)
        time.sleep(.01)
    raise TimeoutError(cmd)
runtime.register()
assert call(op="inspect")['active']=='Cube'
assert call(op="move",axis='X',value=2,rev=0)['active']=='Cube'
assert bpy.data.objects['Cube'].location.x==2
assert 'error' in call(op="move",axis='Z',value=3,rev=7)
result=call(op='save',rev=0)
assert (runtime.workspace()/result['file']).exists(),result
p=call(op='list')['projects'][0]
assert call(op='open',name=p,rev=0)['rev']==1
assert bpy.data.objects['Cube'].location.x==2
z=call(op='export',name=p)['file']
inbox=runtime.workspace()/'Inbox'
inbox.mkdir(exist_ok=True)
shutil.copy(runtime.workspace()/z,inbox/'Reimport.zip')
imported=call(op='import',name='Reimport.zip')
assert imported.get('projects'), imported
assert 'error' not in call(op='material',rgba=[.01,.12,.8,1],rev=1)
assert 'error' in call(op='open',name='../not.blend',rev=1)
if bpy.app.version == (5, 3, 1):
    import struct
    r=bpy.context.scene.render
    for w,h in ((1080,1920),(1920,1080)):
        r.resolution_x,r.resolution_y=w,h
        result=call(op='preview',rev=1)
        path=runtime.workspace()/result['file']
        assert struct.unpack('>II',path.read_bytes()[16:24]) == (w//6,h//6)
        assert (r.resolution_x,r.resolution_y)==(w,h)
        print('PREVIEW', w//6, h//6, flush=True)
runtime.unregister()
print('BRIDGE_PASS')
