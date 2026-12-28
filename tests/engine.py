"""Run from the repository with the pinned Blender binary."""
import sys,json,os,time,zipfile
from pathlib import Path
sys.path.insert(0,os.getcwd())
import bpy, mathutils
from studio import actions as a, projects
hashes={(5,2,0):b'fbe6228777e7',(5,3,1):b'6dba84d904e6',(5,1,2):b'ec6e62d40fa9'}
assert bpy.app.build_hash == hashes[bpy.app.version]
out=Path(os.environ['OUTPUT']).resolve()
out.mkdir(exist_ok=True,parents=True)
work = out/'work'
work.mkdir()
bpy.utils.register_class(a.STUDIO_OT_translate)
a.execute(dict(op='select',name='Cube'))
bpy.ops.ed.undo_push(message='Start')
a.execute(dict(op='move',axis='X',value=1.25))
assert bpy.data.objects['Cube'].location.x==1.25
bpy.ops.ed.undo_push(message='Moved')
a.execute(dict(op='undo'))
assert bpy.data.objects['Cube'].location.x==0
a.execute(dict(op='redo'))
assert bpy.data.objects['Cube'].location.x==1.25
a.execute(dict(op='move',axis='X',value=-1.25))
a.execute(dict(op='material',rgba=[.015,.25,.65,1]))
a.execute(dict(op='key'))
a.execute(dict(op='frame',value=24))
a.execute(dict(op='move',axis='Z',value=.25))
a.execute(dict(op='key'))
a.execute(dict(op='frame',value=1))
a.execute(dict(op='edit'))
a.execute(dict(op='subdivide'))
a.execute(dict(op='edit'))
assert len(bpy.data.objects['Cube'].data.vertices)==26
obj=bpy.data.objects['Cube']
mod=obj.modifiers.new('Edge light','BEVEL')
mod.width=.075
mod.segments=4
bpy.ops.mesh.primitive_plane_add(size=80,location=(0,0,-1))
bpy.context.scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value=.75
bpy.data.objects['Light'].data.shadow_soft_size = 1.6
bpy.data.objects['Light'].data.energy = 1600
bpy.data.objects['Camera'].data.lens=68
a.execute(dict(op='select',name='Cube'))
source=work/'مكعب.blend'
a.save(source,False)
lib=work/'models'/'library.blend'
lib.parent.mkdir()
bpy.data.libraries.write(str(lib),{bpy.data.materials.new('Linked')})
with bpy.data.libraries.load(str(lib),link=True,relative=True) as (_,target):
    target.materials=['Linked']
obj.data.materials.append(target.materials[0])
for d in ('أ','ب'):
    path=work/d/'color.png'
    path.parent.mkdir()
    image=bpy.data.images.new(d,4,4)
    image.filepath_raw=str(path)
    image.file_format='PNG'
    image.save()
    image.use_fake_user=True
    image.filepath='//'+d+'/color.png'
a.save(work/'مشهد.blend',False)
projects.export_tree(work,out/'scene.zip')
files=projects.intake(out/'scene.zip',out/'library')
assert {x.name for x in files}=={'library.blend','مكعب.blend','مشهد.blend'}
p=next(x for x in files if x.name=='مشهد.blend')
a.open_project(p)
cube=bpy.data.objects['Cube']
assert abs(cube.active_material.diffuse_color[2]-.65)<1e-5
assert abs(cube.active_material.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value[2]-.65)<1e-5
assert cube.data.materials[1].library and not cube.data.materials[1].is_missing
assert len([im for im in bpy.data.images if 'color.png' in im.filepath and Path(bpy.path.abspath(im.filepath)).exists()])==2
a.execute(dict(op='frame',value=24))
assert cube.location.z==.25
a.execute(dict(op='frame',value=1))
assert cube.location.z==0
a.execute(dict(op='select',name='Cube'))
print('ROUND_TRIP',a.scene_info())
ops={ns:sorted(x for x in dir(getattr(bpy.ops,ns)) if not x.startswith('_')) for ns in dir(bpy.ops) if not ns.startswith('_')}
(out/'operators.json').write_text(json.dumps(ops,indent=1,sort_keys=True))
print('OPERATORS',sum(map(len,ops.values())))
for label,samples,pixels,denoise in [('low',2,384,False),('clean',2,384,True),('half',2,192,False),('reference',32,384,False)]:
    t=time.monotonic()
    a.preview(out/(label+'.png'),samples,pixels,denoise)
    print('CYCLES_CPU',label,round(time.monotonic()-t,3))
bpy.ops.ed.undo_push(message='Before camera')
a.execute(dict(op='camera',meters=2))
cam=bpy.context.scene.camera
delta=cube.matrix_world.translation-cam.matrix_world.translation
assert abs(delta.length-2)<1e-5 and (cam.rotation_quaternion @ mathutils.Vector((0,0,-1))).dot(delta.normalized())>.999
a.execute(dict(op='undo'))
assert bpy.context.scene.camera.name=='Camera'
a.execute(dict(op='take',keys=[[1,0,0,2,1,0,0,0],[24,2,0,2,1,0,0,0]]))
assert bpy.context.scene.camera.animation_data.action and bpy.data.objects['Camera']
print('ENGINE_PASS')
