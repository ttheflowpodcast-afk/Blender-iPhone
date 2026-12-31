import bpy
objects=bpy.context.scene.objects
assert objects['East'].active_material.name=='Shared'
node=next(n for n in objects['West'].active_material.node_tree.nodes if n.type=='TEX_IMAGE')
assert node.image.packed_file and node.image.colorspace_settings.name=='sRGB'
assert node.image.filepath_raw.startswith('//Madar/') and list(node.image.size)==[768,768]
mapping=next(n for n in objects['West'].active_material.node_tree.nodes if n.type=='MAPPING')
assert tuple(mapping.inputs['Scale'].default_value)==(12,12,1)
print('UV_REPEAT_COPY_ONLY_PASS')
print('ZELLIGE_OFFLINE_REOPEN_PASS')
