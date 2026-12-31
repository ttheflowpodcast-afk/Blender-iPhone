import sys,bpy
from pathlib import Path
sys.path.insert(0,str(Path.cwd()/'Madar'))
from Engine.edit import curves
s=bpy.context.scene
assert (s.frame_start,s.frame_end,s.render.fps)==(1,720,24)
assert sorted(x.frame for x in s.timeline_markers)==[1,97,193,289,385,529,649]
assert {1,97,193,289,384,385,528,529,649}.issubset({round(k.co.x) for c in curves(s.camera) for k in c.keyframe_points})
for f in (384,385,528,529):
    s.frame_set(f)
    print('SHOT',f, list(s.camera.location))
print('COLD_SHOT_MARKERS_PASS')
