import bpy, os
from pathlib import Path
base=Path(os.environ['MADAR_CASE'])
folder=base/'أرشيف تجريبي'
folder.mkdir()
s=bpy.context.scene
s.unit_settings.system='METRIC'
s.unit_settings.scale_length=1
cube=bpy.data.objects['Cube']
cube.name='مكعب'
cube['proof']='preserved'
cube.data.materials.clear()
material=bpy.data.materials.new('Clay')
material.use_nodes=True
material.diffuse_color=(.72,.21,.05,1)
cube.data.materials.append(material)
img=bpy.data.images.new('External',width=4,height=4)
img.file_format='PNG'
img.filepath_raw=str(folder/'لون.png')
img.save()
material.node_tree.nodes.new('ShaderNodeTexImage').image=img
bpy.ops.wm.save_as_mainfile(filepath=str(folder/'Input.blend'),compress=False)
img.filepath='//لون.png'
bpy.ops.wm.save_as_mainfile(filepath=str(folder/'Input.blend'),compress=False)
