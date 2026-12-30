import bpy,os
from pathlib import Path
from bpy_extras.object_utils import world_to_camera_view
s=bpy.context.scene
cube=s.objects['مكعب']
assert tuple(cube.matrix_world.translation)==(1,0,0)
assert s.unit_settings.system=='METRIC' and s.unit_settings.scale_length==1
assert s.frame_current==24 and s.camera.name=='Madar Camera'
assert s.objects['Camera'] and s.objects['Light']
assert cube['proof']=='preserved' and len(cube.data.vertices)==8
assert cube.active_material.name=='Clay' and abs(cube.active_material.diffuse_color[0]-.72)<1e-5
tex=next(n for n in cube.active_material.node_tree.nodes if n.type=='TEX_IMAGE')
assert tex.image.filepath=='//لون.png',tex.image.filepath
assert Path(bpy.path.abspath(tex.image.filepath)).is_file()
for v in cube.data.vertices:
    point=world_to_camera_view(s,s.camera,cube.matrix_world @ v.co)
    assert 0<point.x<1 and 0<point.y<1 and point.z>0
print('COLD_REOPEN_PASS',bpy.app.version_string,bpy.data.filepath)
