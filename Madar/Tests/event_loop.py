"""Send the same C requests as Swift, serviced by the actual persistent UI timer."""
import bpy, ctypes as c, json, os, traceback
from pathlib import Path
from madar import runtime
from madar.documents import root

if os.environ.get('MADAR_KIT')=='1':
    from madar.exchange import location
else:
    import _phone_studio
    location=Path(_phone_studio.__file__)
lib=c.CDLL(str(location.with_name('Wire.so')))
lib.madar_command.restype=c.c_uint64
lib.madar_command.argtypes=[c.c_char_p]
lib.madar_reply.argtypes=[c.c_uint64,c.c_char_p,c.c_int]
buffer=c.create_string_buffer(1048577)
base=Path(os.environ['MADAR_CASE'])
rev=0
def call(op, error=None, **values):
    global rev
    data={'op':op,'rev':rev,**values}
    tid=lib.madar_command(json.dumps(data).encode())
    assert tid
    while not (size:=lib.madar_reply(tid,buffer,len(buffer))):
        yield .012
    assert size>0, data
    result=json.loads(buffer.value)
    assert result.get('error')==error,(data,result)
    rev=result.get('rev',rev)
    print(op, result.get('active'),result.get('position'),result.get('frame'),flush=True)
    return result

def run():
    api=lib
    api.madar_test_request.restype=c.c_uint64
    api.madar_test_poll.argtypes=[c.c_uint64]
    tid=api.madar_test_request()
    assert tid
    while not (value:=api.madar_test_poll(tid)):
        yield .01
    assert value==1
    print('SWIFT_CPP_BLENDER_PASS',flush=True)
    from uuid import uuid4
    marker=str(uuid4()).upper()
    guest=base/'Documents'/'Data'/'Application'/str(uuid4())/'Documents'/'Madar'
    guest.parent.mkdir(parents=True)
    root().rename(guest)
    proof=guest/('.mount-'+marker)
    proof.write_text(marker)
    yield from call('inspect', mount=str(guest),marker=marker)
    proof.unlink()
    assert root()==guest
    yield from call('open',name='absent/never.blend',error='missingFile')
    name='أرشيف تجريبي/Input.blend'
    loaded=yield from call('open',name=name)
    assert loaded['rev']==1
    yield from call('frame',rev=0,value=12,error='stale')
    selected=yield from call('pick',x=.5,y=.5)
    assert selected['active']=='مكعب'
    yield from call('begin',axis='X',tool='move')
    for amount in [.25,.5,1]:
        yield from call('change',value=amount)
    changed=yield from call('commit')
    assert changed['position']==[1,0,0]
    back=yield from call('undo')
    assert back['position']==[0,0,0],back
    again=yield from call('redo')
    assert again['position']==[1,0,0]
    target=yield from call('camera')
    assert target['camera']=='Madar Camera'
    from mathutils import Vector
    start=bpy.context.scene.camera.matrix_world.copy()
    for axis in ('forward','right','up','pan','tilt','roll'):
        for v in (.1,.25):
            result=yield from call('cameraSlide',axis=axis,gesture='slide',value=v)
        current=bpy.context.scene.camera.matrix_world
        if axis in ('forward','right','up'):
            assert abs((current.translation-start.translation).length-.25)<1e-5
        else:
            assert current.to_quaternion().rotation_difference(start.to_quaternion()).angle>.001
        assert result['active']==target['active'] and result['mutation']==target['mutation']
        yield from call('cameraCancel')
        assert all(abs(x-y)<1e-5 for a,b in zip(start,bpy.context.scene.camera.matrix_world) for x,y in zip(a,b))
    moved=yield from call('cameraCommit',axis='forward',gesture='done',value=.4)
    assert moved['mutation']==target['mutation']+1
    assert abs((Vector(moved['cameraPosition'])-start.translation).length-.4)<1e-5
    restored=yield from call('undo')
    assert (Vector(restored['cameraPosition'])-start.translation).length<1e-5
    print('CAMERA_CONTROL_PASS',flush=True)
    yield from call('frame',value=24)
    out=yield from call('save',name='RoundTrip.blend')
    assert not out['dirty']
    print('SWIFT_ROUND_TRIP_PASS',out['file'],flush=True)
    if os.environ.get('MADAR_MORE'):
        from extra import more
        yield from more(call)
    imported=yield from call('import',name='Multiple.zip')
    assert len(imported['projects'])==2
    yield from call('open',name=imported['projects'][1])
    kora=yield from call('import',name='Kora.blend')
    opened=yield from call('open',name=kora['projects'][0])
    assert len(opened['objects'])>=200
    from regression import cycles
    import shutil
    second=root()/'Projects'/'مع مسافات'/'Input.BLEND'
    second.parent.mkdir()
    shutil.copy2(root()/'Projects'/name,second)
    yield from cycles(call,'مع مسافات/Input.BLEND')
    print('IMPORT_KORA_PASS',flush=True)
    if os.environ.get('MADAR_DEPTH'):
        from regression import maps
        yield from maps(call,os.environ['MADAR_DEPTH'])
    from regression import assistant
    yield from assistant(call)
    from regression import chat_batches
    yield from chat_batches(call)
    if os.environ.get("MADAR_CHAT_ALL")=="1":
        from chat_extended import exercise
        yield from exercise(call)
    guest.rename(base/'Documents'/'Madar')
    print('GUEST_ROOT_PASS',flush=True)
    print('EVENT_LOOP_PASS',flush=True)
    os._exit(0)

sequence=run()
def test():
    try:
        return next(sequence)
    except BaseException:
        traceback.print_exc()
        os._exit(1)
bpy.app.timers.register(test,first_interval=.65,persistent=True)
