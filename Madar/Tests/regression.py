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
