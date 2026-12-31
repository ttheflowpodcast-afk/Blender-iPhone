"""Private test transport for the unmodified Kit exchange. Runs only on the Linux host."""
import bpy, ctypes as c, json, os, traceback,sys,time
from pathlib import Path
from madar.exchange import location
from madar import runtime
from madar.documents import root
lib=c.CDLL(str(location.with_name('Wire.so')))
lib.madar_command.restype=c.c_uint64
lib.madar_command.argtypes=[c.c_char_p]
lib.madar_reply.argtypes=[c.c_uint64,c.c_char_p,c.c_int]
buffer=c.create_string_buffer(1048577)
folder=Path(os.environ['HOME'])
rev=0
def call(**kw):
    global rev
    kw.setdefault('rev',rev)
    tid=lib.madar_command(json.dumps(kw).encode())
    assert tid,kw['op']
    while not (n:=lib.madar_reply(tid,buffer,len(buffer))): yield .01
    assert n>0
    data=json.loads(buffer.value)
    rev=data.get('rev',rev)
    return data

def run():
    scene=yield from call(op='open',name='test/Kora.blend')
    assert 'error' not in scene,scene
    o=next((o for o in bpy.context.scene.objects if o.type=='MESH' and o.active_material and
            o.visible_get() and o.dimensions.length<3 and 'Body' in o.name),None)
    if not o: o=next(o for o in bpy.context.scene.objects if o.type=='MESH' and o.active_material and o.visible_get() and o.dimensions.length<3)
    print('TEST SUBJECT',o.name,scene['camera'],scene['fps'],scene['last'],flush=True)
    yield from call(op='select',name=o.name)
    yield from call(op='range',first=1,last=120)
    yield from call(op='frame',value=1)
    (folder/'ready').touch()
    deadline=time.monotonic()+500
    while not (folder/'stop').exists() and time.monotonic()<deadline:
        path=folder/'input'
        if path.exists():
            values=json.loads(path.read_bytes())
            path.unlink()
            answer=yield from call(**values)
            result={k:answer[k] for k in ('rpc','review','ticket','scope','reviewFiles','error','output','frame','file','mutation') if k in answer}
            result['counts']=[len(bpy.data.lights),len(bpy.context.scene.objects)]
            (folder/'out.tmp').write_text(json.dumps(result))
            (folder/'out.tmp').rename(folder/'out')
        yield .012
    os._exit(0)
seq=run()
def tick():
    try:return next(seq)
    except BaseException:traceback.print_exc();os._exit(1)
bpy.app.timers.register(tick,first_interval=.6,persistent=True)
