import bpy
s=bpy.context.scene
from pathlib import Path
import sys
sys.path.insert(0,str(Path.cwd()/'Madar'))
from Engine.edit import curves
keys=sorted({int(k.co.x) for c in curves(s.camera) for k in c.keyframe_points})
assert keys==[1,73],keys
assert abs(bpy.data.objects['Underbody'].active_material.roughness-.42)<.001
assert any(obj.name.startswith('Madar Rim') and obj.data.energy==380 for obj in s.objects)
print('MCP_COLD_REOPEN_PASS',keys)
