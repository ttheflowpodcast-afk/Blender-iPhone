"""Studio Orbit startup. Only load the bundled, signed application framework."""
import bpy
from pathlib import Path
import traceback
from . import panel

engine = api = movie_task = None
error_count = 0
opened = False
panel_active = False


def load_framework(bundle):
    import ctypes as c
    lib = c.CDLL(str(bundle/'Frameworks/Orbit.framework/Orbit'))
    ptr = c.POINTER(c.c_double)
    for name, result, args in [
            ('start',c.c_int,[]),('end',None,[]),('next',c.c_char_p,[]),
            ('pose',c.c_int,[ptr]),('state',None,[ptr,c.c_char_p]),
            ('note',None,[c.c_char_p,c.c_int]),('share',None,[c.c_char_p])]:
        fn = getattr(lib,'orbit_'+name)
        fn.argtypes,fn.restype = args,result
    lib.orbit_progress.argtypes=[c.c_int,c.c_int]
    lib.orbit_progress.restype=None
    for suffix, result, args in [
            ('open',c.c_int,[c.c_char_p,c.c_int,c.c_int]),
            ('frame',c.c_int,[c.c_char_p,c.c_int]),('clear',None,[]),
            ('finish',None,[c.c_int]),('status',c.c_int,[])]:
        func=getattr(lib,'movie_'+suffix)
        func.argtypes,func.restype=args,result
    return lib


def initialize(ctx):
    space = ctx.space_data
    for attr in ('show_region_toolbar','show_region_ui','show_region_header',
                 'show_region_tool_header','show_region_hud','show_gizmo'):
        if hasattr(space,attr):
            setattr(space,attr,False)
    space.overlay.show_text=False
    space.overlay.show_cursor=False
    space.overlay.show_extras=False
    space.overlay.show_relationship_lines=False
    if not ctx.screen.show_fullscreen:
        bpy.ops.screen.screen_full_area(use_hide_panels=True)


def tick():
    global engine,api,error_count,movie_task,opened
    try:
        import ctypes as c
        from .viewport import Workspace
        if engine is None:engine=Workspace()
        ctx=bpy.context
        if not ctx.window_manager.windows:return .1
        w=ctx.window_manager.windows[0]
        area=next((a for a in w.screen.areas if a.type=='VIEW_3D'),None)
        if not area:return .2
        region=next((v for v in area.regions if v.type=='WINDOW'),None)
        if not region or not api.orbit_start():return .1
        with ctx.temp_override(window=w,area=area,region=region):
            if engine.initial:
                initialize(ctx)
                engine.initial=False
                return .08
            status=None
            for _ in range(32):
                data=api.orbit_next()
                if not data:break
                cmd=data.decode()
                if movie_task is not None:
                    if cmd=='cancelMovie':
                        movie_task.close()
                        movie_task=None
                    continue
                if cmd=='movie':
                    from .movie import export_movie
                    engine.play=None
                    movie_task=export_movie(api,ctx.scene)
                    break
                try:
                    result=engine.command(ctx,cmd)
                except Exception as err:
                    traceback.print_exc()
                    api.orbit_note(str(err)[:100].encode(),4)
                    break
                if cmd.startswith('open '):
                    opened=True
                    return .04
                if cmd in ('undo','redo'):
                    return .04
                if isinstance(result,Path):api.orbit_share(str(result).encode())
                elif result:status=result
            if movie_task is not None:
                try:next(movie_task)
                except StopIteration:movie_task=None
                except Exception as err:
                    traceback.print_exc()
                    api.orbit_note(str(err)[:100].encode(),5)
                    movie_task=None
                return .04
            if status:
                msg,kind={'selected':('Selected',1),'key':('◆  Keyframe',1),
                          'take':('✓  Take',3),'saved':('✓  Documents / Studio',3)}[status]
                api.orbit_note(msg.encode(),kind)
            pose=(c.c_double*17)()
            if api.orbit_pose(pose):engine.pose(ctx,pose[:])
            engine.animate(ctx)
            numbers,label=engine.snapshot(ctx)
            api.orbit_state((c.c_double*len(numbers))(*numbers),label.encode())
            if opened:
                api.orbit_note(b'Project opened',3)
                opened=False
        error_count=0
        return 1/60
    except Exception:
        traceback.print_exc()
        error_count+=1
        if error_count>=5:
            if api:api.orbit_end()
            return None
        return .3


def register():
    global api,panel_active
    app=next((p for p in Path(__file__).resolve().parents if p.suffix=='.app'),None)
    if app and (app/'Frameworks/Orbit.framework/Orbit').exists():
        try:
            api=load_framework(app)
            bpy.context.preferences.view.show_splash=False
            bpy.context.preferences.filepaths.use_scripts_auto_execute=False
            bpy.app.timers.register(tick,first_interval=.05,persistent=True)
            return
        except Exception:
            traceback.print_exc()
    panel.register()
    panel_active=True


def unregister():
    global api,panel_active,engine,opened,error_count
    if bpy.app.timers.is_registered(tick):bpy.app.timers.unregister(tick)
    if api:api.orbit_end()
    if panel_active:panel.unregister()
    api=engine=None
    opened=panel_active=False
    error_count=0
