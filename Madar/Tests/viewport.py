"""Capture the uncomposited Blender surface after opening Kora. Run under Xvfb."""
import bpy
import json
import os
import sys
import traceback
import subprocess
from pathlib import Path
base=Path(os.getenv('MADAR_PROBE_SOURCE','Madar')).resolve()
sys.path.insert(0,str(base))
from Engine.session import fullscreen

destination=Path(os.environ['MADAR_CAPTURE'])
phase=0
def probe():
    global phase
    try:
        w=bpy.context.window_manager.windows[0]
        area=next(a for a in w.screen.areas if a.type=='VIEW_3D')
        region=next(r for r in area.regions if r.type=='WINDOW')
        with bpy.context.temp_override(window=w,area=area,region=region):
            if phase in (0,2):
                fullscreen(bpy.context)
            elif phase==1:
                bpy.ops.wm.open_mainfile(filepath=str(Path('Madar/Resources/Kora.blend').resolve()),
                                         load_ui=False,use_scripts=False)
            elif phase==3:
                area.spaces.active.shading.color_type='MATERIAL'
                area.tag_redraw()
            elif phase==4:
                dims={r.type:[r.width,r.height] for r in area.regions}
                print('REGIONS',json.dumps(dims),flush=True)
                # Xvfb has no readable GL front buffer with some Mesa drivers.
                subprocess.run(['ffmpeg','-nostdin','-loglevel','error','-y','-f','x11grab',
                                '-video_size','390x844','-i',os.environ['DISPLAY'],
                                '-frames:v','1',str(destination)],check=True,timeout=10)
                assert destination.is_file()
                os._exit(0)
        phase+=1
        return .55
    except Exception:
        traceback.print_exc()
        os._exit(1)
bpy.app.timers.register(probe,first_interval=.4,persistent=True)
