"""Optional full chat catalog pass using synthetic Responses stream fixtures and real Blender."""
import bpy
import json
import zipfile
from pathlib import Path
from madar.documents import root


def exercise(call):
    s=yield from call('new',discard=True)
    schema=json.loads((yield from call('chatTools'))['rpc'])['parameters']
    tools={item['properties']['action']['enum'][0] for item in schema['properties']['actions']['items']['anyOf']}
    print('CATALOG',len(tools),flush=True)
    checked=set()
    def batch(*steps):
        nonlocal s
        args=[dict(action=k,**values) for k,values in steps]
        tool=dict(type='function_call',name='edit_scene',namespace='madar',status='completed',
                  arguments=json.dumps(dict(summary='اختبار',actions=args)))
        line='data: '+json.dumps(dict(type='response.completed',response=dict(status='completed',output=[tool])))
        target=dict(target=s['active'],uid=s['activeID'],document=s['file'],mutation=s['mutation'],frame=s['frame'])
        yield from call('chatReview',chatFixture=line,**target)
        s=yield from call('chatEdit',chatFixture=line,**target)
        receipt=json.loads(s['rpc'])
        assert receipt['done']==len(steps),(steps,receipt)
        if 'backup' in receipt:
            backup=(root()/'Projects'/s['file']).with_name(receipt['backup'])
            assert backup.is_file() and backup.stat().st_size>8192
        checked.update(k for k,_ in steps)
        print('DONE',','.join(k for k,_ in steps),flush=True)
    yield from batch(('object_create',dict(kind='plane')),('rename',dict(label='Test Plane')),
                     ('transform',dict(tool='move',axis='Z',value=.5)),('collection',dict(label='اختبار')))
    assert s['position'][2]==.5 and 'Test Plane' in bpy.data.collections['اختبار'].objects
    uid=s['activeID']
    yield from batch(('mesh_edit',dict(kind='enter')),('mesh_edit',dict(kind='all')),
                     ('mesh_form',dict(kind='extrude',value=.5,segments=1)),('mesh_edit',dict(kind='exit')))
    assert len(bpy.context.active_object.data.vertices)==8
    yield from batch(('material_set',dict(r=.4,g=.2,b=.1,roughness=.32,metallic=.8)),
                     ('modifier',dict(kind='BEVEL',copies=2)),('roughness',dict(value=.25)),
                     ('smooth',dict(enabled=True)),('duplicate',dict(linked=False)))
    assert abs(bpy.context.active_object.active_material.roughness-.25)<1e-5 and s['activeID']!=uid
    yield from batch(('delete',{}))
    yield from batch(('undo',{}))
    yield from batch(('redo',{}))
    yield from batch(('object_select',dict(uid=uid)),('focus',{}),('light_set',dict(kind='POINT',watts=55)),
                     ('light_add',dict(kind='AREA')),('light_color',dict(r=1,g=.4,b=.3)),('light_power',dict(value=358)))
    assert bpy.context.active_object.data.energy==358
    yield from batch(('world',dict(r=.1,g=.3,b=.5,strength=.6)),('exposure',dict(value=.1)),
                     ('object_select',dict(uid=uid)),('camera_set',dict(create=True,lens=40,focus=7)),
                     ('lens',dict(value=55)),('camera_move',dict(axis='right',value=.1)),('aspect',dict(portrait=False)),
                     ('view',dict(kind='CAMERA')),('panel',dict(kind='camera')))
    assert s['width']==1920 and s['lens']==55 and json.loads(s['rpc'])['panel']=='camera'
    yield from batch(('timeline_set',dict(first=1,last=50,fps=24)),('shot_markers',dict(frames=[10,20])),
                     ('keyframes',{}),('frame_set',dict(frame=25)),('transform',dict(tool='move',axis='Z',value=.3)),
                     ('keyframes',{}),('animation_curves',dict(kind='LINEAR')),('frame_set',dict(frame=1)))
    assert s['frame']==1 and s['last']==50 and len(bpy.context.scene.timeline_markers)==2
    yield from batch(('camera_path',dict(seconds=1)),('camera_select',{}),('render_configure',dict(engine='CYCLES',samples=1)))
    yield from batch(('png',dict(width=320,samples=1)))
    dest=Path(s['output'])
    assert dest.read_bytes().startswith(bytes.fromhex('89504e470d0a1a0a'))
    print('FRAME',dest,flush=True)
    yield from batch(('project_save_copy',dict(title='تجربة')))
    assert (root()/'Projects'/s['file']).with_name('تجربة.blend').is_file()
    yield from batch(('project_export',{}))
    assert zipfile.is_zipfile(s['output'])
    yield from batch(('primitive',dict(kind='cone')))
    s=yield from call('open',name='Fixture/Rig.blend',discard=True)
    s=yield from call('select',name='Cube')
    yield from batch(('shape_key',dict(index=1,value=.6)))
    assert abs(bpy.data.objects['Cube'].data.shape_keys.key_blocks[1].value-.6)<1e-5
    s=yield from call('select',name='Armature')
    yield from batch(('bone_pose',dict(index=0,x=30,y=0,z=-30)))
    assert abs(bpy.data.objects['Armature'].pose.bones[0].rotation_euler.x-.523599)<1e-5
    approval=dict(target=s['active'],uid=s['activeID'],document=s['file'],mutation=s['mutation'],frame=s['frame'])
    yield from call('chatReview',actions=[dict(action='mp4',width=320,samples=1,first=1,last=3)],**approval)
    for frame in (1,2,3):
        rendered=yield from call('sequence',width=320,samples=1,engine='CYCLES',device='CPU',job='A032C9',frame=frame)
        assert Path(rendered['output']).is_file()
    print('VIDEO_FRAMES_PASS',Path(rendered['output']).parent,flush=True)
    assert tools-checked=={'mp4'},tools-checked
    print('CHAT_EXTENDED_PASS',len(checked),'MP4 frames only',flush=True)
