"""Rebuild the bundled silent loop in a fresh Blender 5.3.1 process."""
import bpy, math, sys
from pathlib import Path
from mathutils import Vector
from math import sin,cos,tau
assert bpy.app.version==(5,3,1)
out=Path(sys.argv[sys.argv.index('--')+1])
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene
s.render.engine='CYCLES'
s.render.resolution_x=768
s.render.resolution_y=432
s.render.resolution_percentage=100
s.render.fps=24
s.frame_start=1
s.frame_end=48
s.cycles.samples=2
s.cycles.max_bounces=2
s.cycles.use_denoising=True
s.world=bpy.data.worlds.new("Dusk")
s.world.color=(.008,.014,.032)
s.view_settings.look='AgX - Medium High Contrast'
def mat(name,c,m,r):
    a=bpy.data.materials.new(name)
    a.use_nodes=True
    p=a.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value=(*c,1)
    p.inputs['Metallic'].default_value=m
    p.inputs['Roughness'].default_value=r
    return a
def aim(o,target=(0,0,0)):
    o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
def light(x,y,z,p,c,w,h):
    bpy.ops.object.light_add(type='AREA',location=(x,y,z))
    a=bpy.context.object
    a.data.energy=p
    a.data.color=c
    a.data.shape='RECTANGLE'
    a.data.size=w
    a.data.size_y=h
    aim(a)
light(-3,-4,5,1050,(1,.81,.61),1.4,5)
light(2,1,3,1350,(.62,.77,1),.7,6)
light(4,-3,-1,750,(1,.26,.08),1,4)
light(-3,2,0,950,(.18,.42,1),2,4)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-2.35))
bpy.context.object.data.materials.append(mat("Slate",(.022,.038,.08),.24,.32))
def knot(t):
    return Vector((.47*(sin(t)+2*sin(2*t)),.5*(-sin(3*t)),.47*(cos(t)-2*cos(2*t))))
verts=[];faces=[]
n=168
profile=[(-.43,.78),(-.43,.94),(-.27,1),(.27,1),(.43,.94),(.43,.78)]
for i in range(n):
    t=i*tau/n
    center=knot(t)
    d=(knot(t+.001)-knot(t-.001)).normalized()
    a=d.orthogonal().normalized()
    b=d.cross(a)
    for j,(z,r) in enumerate(profile):
        for k in range(48):
            v=tau*k/48
            verts.append(center+d*z*.075+r*.412*(cos(v)*a+sin(v)*b))
            start=(len(profile)*i+j)*48
            nxt=(len(profile)*i+(j+1)%len(profile))*48
            faces.append([start+k,start+(k+1)%48,nxt+(k+1)%48,nxt+k])
mesh=bpy.data.meshes.new("Orbit · 168 fins")
mesh.from_pydata(verts,[],faces)
mesh.update()
o=bpy.data.objects.new("Orbit",mesh)
s.collection.objects.link(o)
mesh.materials.append(mat("Ember",(.92,.165,.018),.74,.26))
mesh.materials.append(mat("Champagne",(1,.59,.20),.83,.2))
for f in mesh.polygons:
    f.use_smooth=True
    f.material_index=int(f.index//48%6==1)
for frame in range(1,50):
    t=(frame-1)*tau/48
    o.rotation_euler=(.24*sin(t),.55+t,.32+.28*cos(t))
    o.keyframe_insert(data_path='rotation_euler',frame=frame)
bpy.ops.object.camera_add(location=(0,-10.3,1.75))
s.camera=bpy.context.object
s.camera.data.lens=47
aim(s.camera,(0,0,-.03))
s.frame_set(1)
s.render.filepath=str(out/'frames')+'/'
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Orbit.blend'),compress=True)
bpy.ops.render.render(animation=True)
