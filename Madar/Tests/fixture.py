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

if os.environ.get('MADAR_CHAT_ALL')=='1':
    bpy.ops.wm.read_homefile(use_factory_startup=True, load_ui=False)
    cube=bpy.data.objects['Cube']
    cube.shape_key_add(name='Basis')
    key=cube.shape_key_add(name='Lift')
    key.data[0].co.z+=.7
    bpy.ops.object.armature_add()
    bpy.context.active_object.pose.bones[0].rotation_mode='XYZ'
    target=base/'Documents'/'Madar'/'Projects'/'Fixture'
    target.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(target/'Rig.blend'))
