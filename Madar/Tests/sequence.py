"""Render and validate 1080p production path independently of the iOS encoder."""
import os, sys, bpy, struct
from pathlib import Path
sys.path.insert(0,str(Path.cwd()/'Madar'))
from Engine.render import image
s=bpy.context.scene
folder=Path(os.environ['SEQUENCE'])
folder.mkdir(exist_ok=True)
width,height=(1080,1920) if os.environ.get('PORTRAIT')=='1' else (1920,1080)
s.render.resolution_x,s.render.resolution_y=width,height
old=(s.render.engine,s.render.resolution_x,s.cycles.samples,s.cycles.use_denoising)
for n in [1,2,3]:
    s.frame_set(n)
    p=folder/f'{n:07d}.png'
    image(s,p,width,1)
    with p.open('rb') as f:
        assert struct.unpack('>II',f.read(24)[16:])==(width,height)
    assert old==(s.render.engine,s.render.resolution_x,s.cycles.samples,s.cycles.use_denoising)
print("HD_FRAMES_PASS",width,height)
