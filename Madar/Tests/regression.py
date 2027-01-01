"""UI timer checks on the real VIEW_3D, never infer visibility from RNA flags alone."""
import bpy
from madar.documents import root

def assert_canvas():
    window=bpy.context.window_manager.windows[0]
    area=next(a for a in window.screen.areas if a.type=='VIEW_3D')
    assert window.screen.show_fullscreen
    assert len(window.screen.areas)==1
    for r in area.regions:
        if r.type=='WINDOW':
            assert (r.width,r.height)==(window.width,window.height)
        elif r.type in {'HEADER','TOOL_HEADER','TOOLS','UI','ASSET_SHELF','ASSET_SHELF_HEADER'}:
            assert max(r.width,r.height)<=1, (r.type, r.width, r.height)

def cycles(call, name):
    assert_canvas()
    for i in range(20):
        yield from call('close',discard=True)
        assert_canvas()
        scene=yield from call('open',name=name)
        assert scene['file']==name
        assert_canvas()
        if i<10:
            pick=yield from call('pick',x=.5,y=.5)
            assert pick['active']=='مكعب'
            yield from call('transform',tool='move',axis='X',value=.01)
            save=yield from call('save')
            assert not save['dirty']
            assert abs(save['position'][0]-.01*(i+1))<1e-5
    print('REOPEN_10_VIEWPORT_20_PASS',flush=True)

def maps(call,reference):
    from uuid import uuid4
    import shutil
    shot=yield from call('inspect')
    filename=str(uuid4())+'.png'
    temp=root()/'Inbox'/filename
    shutil.copyfile(reference,temp)
    args=dict(target=shot['active'],document=shot['file'],frame=shot['frame'],uid=shot['activeID'],
              name=filename,kind='depth',model='DepthAnythingV2SmallF16',version='2.0')
    yield from call('dataMap',mutation=-1,error='stale',**args)
    yield from call('dataMap',mutation=shot['mutation'],**args)
    temp.unlink()
    def packed():
        mat=bpy.context.active_object.active_material
        return any(n.type=='TEX_IMAGE' and n.image and n.image.packed_file
                   and n.image.colorspace_settings.name=='Non-Color' and 'Madar' in n.image
                   for n in mat.node_tree.nodes)
    assert packed()
    yield from call('undo')
    assert not packed()
    yield from call('redo')
    assert packed()
    yield from call('save')
    yield from call('close')
    yield from call('open',name=shot['file'])
    assert packed()
    print('PACKED_DEPTH_UNDO_REOPEN_PASS',flush=True)

def assistant(call):
    from pathlib import Path
    caps=yield from call('engines')
    assert 'CYCLES' in caps['engines']
    if caps['metalState']=='notBuilt':
        yield from call('preview',device='METAL',error='notBuilt')
    if not caps['camera']:
        yield from call('camera')
    state=yield from call('inspect')
    before=len(bpy.data.lights)
    args=dict(target=state['active'],document=state['file'],frame=state['frame'],uid=state['activeID'],
              mutation=state['mutation'])
    yield from call('assistantAction',action='anythingElse',amount=0,error='unsupported',**args)
    yield from call('assistantAction',action='warmLight',amount=5000,error='range',**args)
    args.update(action='warmLight',amount=350)
    preview=yield from call('lightPreview',**args)
    assert Path(preview['output']).is_file() and len(bpy.data.lights)==before
    yield from call('assistantAction',**args)
    assert len(bpy.data.lights)==before+1
    yield from call('assistantAction',error='stale',**args)
    yield from call('undo')
    assert len(bpy.data.lights)==before
    print('PROPOSAL_PREVIEW_UNDO_PASS',flush=True)


def chat_batches(call):
    import json
    import bpy
    scene=yield from call('new',discard=True)
    def stamp(s):
        return dict(target=s['active'],uid=s['activeID'],document=s['file'],
                    mutation=s['mutation'],frame=s['frame'])
    tools=json.loads((yield from call('chatTools'))['rpc'])
    assert 'objects' not in tools
    shared=json.loads((yield from call('chatTools',share=True))['rpc'])
    assert len(shared['objects'])==3
    create=dict(action='object_create',kind='sphere')
    delete=dict(action='delete')
    for bad,reason in [([create,delete],'invalid'),([create,dict(action='open')],'unsupported'),
                       ([create,dict(delete,path='/tmp')],'invalid'),([dict(create,uid=8)],'invalid')]:
        yield from call('chatEdit',actions=bad,error=reason,**stamp(scene))
    assert len(bpy.context.scene.objects)==3
    batch=[create,dict(action='transform',axis='X',tool='move',value=2),
           dict(action='material_set',r=1,g=0,b=0,roughness=.4,metallic=.2),
           dict(action='rename',label='كرة'),dict(action='aspect',portrait=True),
           dict(action='camera_move',axis='up',value=.1)]
    yield from call('chatReview',actions=batch,**stamp(scene))
    tool=dict(type='function_call',name='edit_scene',namespace='madar',status='completed',
              arguments=json.dumps(dict(summary='تعديل',actions=batch)))
    line='data: '+json.dumps(dict(type='response.completed',response=dict(status='completed',output=[tool])))
    added=yield from call('chatEdit',chatFixture=line,**stamp(scene))
    assert json.loads(added['rpc'])['done']==len(batch),added['rpc']
    assert added['active']=='كرة' and added['position'][0]==2 and added['width']==1080
    assert bpy.context.active_object.active_material.diffuse_color[0]==1
    yield from call('chatEdit',actions=[delete],error='stale',**stamp(scene))
    removed=yield from call('chatEdit',actions=[delete],**stamp(added))
    assert json.loads(removed['rpc'])['backup'] and len(bpy.context.scene.objects)==3
    restored=yield from call('chatEdit',actions=[dict(action='undo')],**stamp(removed))
    assert 'كرة' in bpy.context.scene.objects,restored['rpc']
    partial=yield from call('chatEdit',actions=[create,dict(action='light_power',value=5),create],**stamp(restored))
    assert json.loads(partial['rpc'])['done']==1 and json.loads(partial['rpc'])['failure']
    detail=[dict(action='primitive',kind='cylinder'),dict(action='smooth',enabled=True),
            dict(action='roughness',value=.3),dict(action='lens',value=45)]
    cylinder=yield from call('chatEdit',actions=detail,**stamp(partial))
    assert json.loads(cylinder['rpc'])['done']==4 and cylinder['lens']==45,cylinder['rpc']
    assert bpy.context.active_object.data.polygons[0].use_smooth
    movie=dict(action='mp4',width=320,samples=1,first=1,last=3)
    yield from call('chatReview',actions=[movie],**stamp(cylinder))
    yield from call('chatReview',actions=[dict(movie,last=150)],error='range',**stamp(cylinder))
    yield from call('chatReview',actions=[dict(movie,width=663)],error='invalid',**stamp(cylinder))
    print('CHAT_BLENDER_PASS',flush=True)
