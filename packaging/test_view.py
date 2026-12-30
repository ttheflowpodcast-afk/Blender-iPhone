"""Run in real Blender UI via --python with the packaged startup module installed."""
import bpy,os,traceback,tempfile
from pathlib import Path
from phone_studio import viewport
folder=Path(tempfile.mkdtemp())
viewport.destination=lambda ext:folder/(f"مشهد تجريبي {len(list(folder.iterdir()))}"+ext)
from phone_studio import initialize
from phone_studio.viewport import Workspace
ctx=bpy.context
ws=Workspace()
step=0
def check():
    global step
    try:
        w=ctx.window_manager.windows[0]
        a=next(a for a in w.screen.areas if a.type=='VIEW_3D')
        r=next(r for r in a.regions if r.type=='WINDOW')
        with ctx.temp_override(window=w,area=a,region=r):
            if step==0:initialize(ctx)
            elif step==1:
                assert ctx.screen.show_fullscreen
                print('AREA',r.width,r.height,flush=True)
                snap=ws.snapshot(ctx)[0]
                print('POSITION',snap,flush=True)
                ws.command(ctx,'pick .5 .5')
                assert ctx.active_object.name=='Cube'
                for cmd in ('X','begin','change 2','commit','key','frame 16','number 3','key','time'):
                    ws.command(ctx,cmd)
                assert ws.snapshot(ctx)[0][-2:]==[1,16]
                assert ctx.active_object.location.x==3
                for cmd in ('camera','lens 35','aspect','track'):
                    ws.command(ctx,cmd)
                assert ctx.scene.render.resolution_y>ctx.scene.render.resolution_x
                packet=[1.,1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]
                ws.pose(ctx,packet)
                ws.command(ctx,'record')
                for i in range(25):
                    packet[0]=1+i/24
                    packet[13]=i/24
                    ws.pose(ctx,packet)
                assert ws.command(ctx,'finish')=='take'
                assert ctx.scene.camera.name.startswith('Studio Take')
                ws.command(ctx,'time')
                assert ws.snapshot(ctx)[0][-1]==40
                ws.command(ctx,'aspect')
                assert ctx.scene.render.resolution_x>ctx.scene.render.resolution_y
                ws.command(ctx,'scene')
                ws.command(ctx,'cube')
                ws.command(ctx,'Y')
                ws.command(ctx,'begin')
                ws.command(ctx,'change 1')
                ws.command(ctx,'cancel')
                assert ctx.active_object.location.y==0
                ws.command(ctx,'focus')
                ctx.active_object.name='تجربة'
                assert ws.command(ctx,'save')=='saved'
                saved=next(folder.glob('*.blend'))
                bad=folder/'bad.blend'
                bad.write_bytes(b'not a project')
                for invalid in (bad,folder/'missing.blend',folder/'bad.txt'):
                    try:ws.command(ctx,'open '+str(invalid))
                    except ValueError:pass
                    else:raise AssertionError('invalid file accepted')
                assert len(list(folder.iterdir()))==2
                ws.command(ctx,'number 9')
                ws.command(ctx,'play')
                ws.initial=False
                ws.command(ctx,'open '+str(saved))
                assert ws.initial and ws.play is None
            elif step==2:
                initialize(ctx)
            else:
                assert ctx.screen.show_fullscreen
                assert ctx.active_object.name=='تجربة'
                assert ctx.active_object.location.y==0
                assert ctx.scene.camera.name.startswith('Studio Take')
                assert ctx.scene.objects['Cube'].location.x==3
                assert ws.snapshot(ctx)[0][6]==1
                print('BLEND_ROUNDTRIP_PASS',flush=True)
                print('STUDIO_VIEW_PASS',flush=True)
                os._exit(0)
        step+=1
        return 1.
    except Exception:
        traceback.print_exc()
        os._exit(1)
bpy.context.preferences.view.show_splash=False
bpy.app.timers.register(check,first_interval=1.,persistent=True)
