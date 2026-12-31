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
