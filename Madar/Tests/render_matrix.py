"""Explicit offscreen engine tests. Run with blender -b --factory-startup --disable-autoexec."""
import os,sys,bpy
from pathlib import Path
sys.path.insert(0,str(Path.cwd()/'Madar'))
from Engine.render import image,intact,capabilities,metal

s=bpy.context.scene
s.render.resolution_x=640
s.render.resolution_y=360
original=s.render.engine
dest=Path(os.environ['MADAR_MATRIX'])
dest.mkdir(parents=True,exist_ok=True)
print('REGISTERED',capabilities(s),'METAL',metal(),flush=True)
for engine in capabilities(s):
    path=dest/(engine+'.png')
    image(s,path,320,2,engine)
    assert s.render.engine==original and intact(path,320,180)
    img=bpy.data.images.load(str(path),check_existing=False)
    data=img.pixels[::4]
    assert max(data)-min(data)>.025
    print('OFFSCREEN_PASS',engine,img.size[:],round(max(data)-min(data),3),flush=True)
    bpy.data.images.remove(img)
if metal()!='detected':
    try:
        image(s,dest/'metal.png',320,1,'CYCLES','METAL')
        raise AssertionError('unexpected fallback')
    except ValueError as e:
        assert str(e)==metal() and not (dest/'metal.png').exists()
        print('NO_SILENT_FALLBACK_PASS',flush=True)
