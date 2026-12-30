"""Reproducible, generated project workloads. No device FPS can be inferred here."""
import bpy
import json
import os
import time
from pathlib import Path

root=Path(os.environ['MADAR_BENCH'])
root.mkdir(exist_ok=False)
records=[]
def fixture(label, count, textures):
    bpy.ops.wm.read_factory_settings(use_empty=False)
    scene=bpy.context.scene
    cube=scene.objects['Cube']
    mat=bpy.data.materials.new('Swatch')
    mat.use_nodes=True
    cube.data.materials.clear()
    cube.data.materials.append(mat)
    for i in range(textures):
        img=bpy.data.images.new('Swatch',width=256,height=256)
        img.generated_color=(.5,i/textures,.2,1)
        img.filepath_raw=str(root/f'swatch-{i}.png')
        img.file_format='PNG'
        img.save()
        img.source='FILE'
        img.pack()
        assert img.packed_file
        mat.node_tree.nodes.new('ShaderNodeTexImage').image=img
    if count>1:
        cube.modifiers.new('Smooth','SUBSURF').levels=2
    for index in range(1,count):
        obj=cube.copy()
        obj.location=((index%20)*2.5,(index//20%20)*2.5,(index//400)*2.5)
        scene.collection.objects.link(obj)
    bpy.context.view_layer.update()
    deps=bpy.context.evaluated_depsgraph_get()
    triangles=0
    for obj in scene.objects:
        if obj.type=='MESH':
            counter=obj.evaluated_get(deps).data
            triangles+=len(counter.loop_triangles)
    path=root/(label+'.blend')
    start=time.perf_counter()
    bpy.ops.wm.save_as_mainfile(filepath=str(path),compress=False)
    save=(time.perf_counter()-start)*1000
    start=time.perf_counter()
    bpy.ops.wm.open_mainfile(filepath=str(path),use_scripts=False,load_ui=False)
    load=(time.perf_counter()-start)*1000
    assert len(bpy.context.scene.objects)==count+2
    assert sum(1 for img in bpy.data.images if img.name.startswith('Swatch') and img.packed_file)==textures
    return dict(workload=label,mesh_instances=count,objects=count+2,triangles=triangles,
                textures_256_rgba8=textures,texture_bytes=textures*256*256*4,viewport=None,
                file_bytes=path.stat().st_size,open_ms=round(load,2),save_ms=round(save,2))

for label,count,textures in [('small',1,1),('medium',64,4),('stress_1',256,8),('stress_2',512,16)]:
    record=fixture(label,count,textures)
    records.append(record)
    print('BENCH',json.dumps(record),flush=True)
for i in range(10):
    bpy.ops.wm.open_mainfile(filepath=str(root/('small.blend' if i%2 else 'medium.blend')),load_ui=False,use_scripts=False)
    assert len(bpy.context.scene.objects)==(3 if i%2 else 66)
(root/'results.json').write_text(json.dumps(records,indent=2)+'\n')
print('BENCH_REOPEN_PASS')
