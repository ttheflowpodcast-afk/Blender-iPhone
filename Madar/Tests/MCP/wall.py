import bpy,sys,os,shutil,traceback
from pathlib import Path
from uuid import uuid4
from madar import runtime
from madar.documents import root
from madar.session import select
import ctypes as c,json
from madar.exchange import location
lib=c.CDLL(str(location.with_name('Wire.so')))
lib.madar_command.restype=c.c_uint64
lib.madar_command.argtypes=[c.c_char_p]
lib.madar_reply.argtypes=[c.c_uint64,c.c_char_p,c.c_int]
buffer=c.create_string_buffer(1048577)
def command(op,**args):
    token=lib.madar_command(json.dumps(dict(op=op,rev=runtime.session.epoch,**args)).encode())
    assert token
    while not (n:=lib.madar_reply(token,buffer,len(buffer))): yield .015
    assert n>0
    state=json.loads(buffer.value)
    assert 'error' not in state,state
    return state
def run():
    yield from command('new')
    scene=bpy.context.scene
    wall=scene.objects['Cube']
    wall.name='West'
    wall.scale=(1,.10,1.2)
    wall.location=(-1.1,0,1.2)
    mat=bpy.data.materials.new('Shared')
    mat.use_nodes=True
    wall.data.materials.clear()
    wall.data.materials.append(mat)
    east=wall.copy()
    east.name='East'
    scene.collection.objects.link(east)
    east.location.x=1.1
    select(bpy.context,wall)
    from mathutils import Vector
    scene.camera.location=(0,-8,2)
    scene.camera.rotation_euler=(Vector((0,0,1.2))-scene.camera.location).to_track_quat('-Z','Y').to_euler()
    scene.world.color=(.4,.4,.4)
    scene.objects['Light'].location=(0,-3,3)
    bpy.context.view_layer.update()
    bpy.ops.ed.undo_push(message='Shared wall')
    snapshot=yield from command('inspect')
    name=str(uuid4())+'.png'
    folder=root()/'Inbox'
    folder.mkdir(exist_ok=True)
    output=Path(os.environ['RESULT'])
    shutil.copyfile(output/'Tile.png',folder/name)
    yield from command('studioTexture',target='West',uid=snapshot['activeID'],document=snapshot['file'],
        frame=snapshot['frame'],mutation=snapshot['mutation'],name=name,role='color',uvRepeat=12)
    (folder/name).unlink()
    def check(expected):
        objects=bpy.context.scene.objects
        assert objects['East'].active_material.name=='Shared'
        assert objects['West'].data==objects['East'].data
        assert (objects['West'].active_material!=objects['East'].active_material)==expected
    check(True)
    yield from command('undo')
    check(False)
    yield from command('redo')
    check(True)
    saved=yield from command('save',name='Zellige.blend')
    shutil.copyfile(root()/'Projects'/saved['file'],output/'Zellige.blend')
    image=yield from command('preview',width=720,samples=5)
    shutil.copyfile(image['output'],output/'Zellige.png')
    print('WALL_SHARED_SLOT_UNDO_REDO_PASS',flush=True)
    os._exit(0)
seq=run()
def test():
    try:return next(seq)
    except BaseException:traceback.print_exc();os._exit(1)
bpy.app.timers.register(test,first_interval=.7,persistent=True)
