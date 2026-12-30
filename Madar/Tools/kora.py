"""Generate the optional Kora exercise entirely with editable Blender geometry."""
import bpy, math, random, os
from mathutils import Vector
from pathlib import Path
out=Path(os.environ['KORA_DIR'])
out.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system='METRIC'
scene.render.engine='CYCLES'
scene.cycles.use_denoising=False
scene.cycles.samples=72
scene.cycles.max_bounces=4
scene.render.resolution_x,scene.render.resolution_y=900,1000
scene.render.resolution_percentage=100
scene.world=bpy.data.worlds.new('Blue hour')
scene.world.use_nodes=True
sky=scene.world.node_tree.nodes.get("Background")
sky.inputs['Color'].default_value=(.008,.041,.091,1)
sky.inputs['Strength'].default_value=.68
scene.view_settings.exposure=-.55
scene.view_settings.look='AgX - Medium High Contrast'
def material(name,color,metal=.1,rough=.3,glow=0):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    mat.diffuse_color=(*color,1)
    mat.metallic=metal
    mat.roughness=rough
    shader=mat.node_tree.nodes.get('Principled BSDF')
    for field,val in [('Base Color',(*color,1)),('Metallic',metal),('Roughness',rough),('Emission Color',(*color,1)),('Emission Strength',glow)]:
        shader.inputs[field].default_value=val
    return mat
shell=material('Tangerine',(.96,.158,.014),.46,.27)
rubber=material('Carbon',(.013,.022,.036),.09,.52)
brass=material('Anodized copper',(.91,.32,.055),.77,.23)
pearl=material('Pearl',(.79,.85,.87),.48,.22)
glass=material('Obsidian',(.008,.033,.077),.82,.10)
lamp=material('Lumen',(.4,.93,1),0,.21,5)
red=material('Beacon',(1,.10,.017),0,.2,6)
land=material('Basalt',(.047,.105,.151),.23,.38)
def part(name,mat,loc,scale,form='sphere',rot=(0,0,0),bevel=0):
    if form=='sphere':
        bpy.ops.mesh.primitive_uv_sphere_add(segments=40,ring_count=24)
    elif form=='cylinder':
        bpy.ops.mesh.primitive_cylinder_add(vertices=48)
    elif form=='rock':
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1)
    else:
        bpy.ops.mesh.primitive_cube_add()
    obj=bpy.context.object
    obj.name=name
    obj.location=loc
    obj.scale=scale
    obj.rotation_euler=rot
    obj.data.materials.append(mat)
    if form=='sphere':
        for poly in obj.data.polygons:poly.use_smooth=True
    if bevel:
        mod=obj.modifiers.new('Radius','BEVEL')
        mod.width=bevel
        mod.segments=3
    return obj
pi=math.pi
rx=(pi/2,0,0)
ry=(0,pi/2,0)
body=part('Kora',shell,(0,0,1.45),(1.05,1.04,1.03))
part('Underbody',rubber,(0,0,.68),(.87,.74,.16),'box',bevel=.2)
for y,r,m in [(-.745,.79,rubber),(-.805,.765,pearl),(-.86,.717,brass),(-.91,.674,rubber)]:
    part('Porthole',m,(0,y,1.5),(r,r,.054),'cylinder',rx,.035)
part('Visor',glass,(0,-.945,1.5),(.63,.245,.63))
for side in [-1,1]:
    part('Optic',lamp,(side*.215,-1.17,1.52),(.041,.026,.114))
    part('Joint',rubber,(side*.96,0,1.43),(.374,.374,.10),'cylinder',ry,.065)
    part('Pivot',brass,(side*1.05,0,1.43),(.3,.3,.06),'cylinder',ry,.05)
    part('Cap',shell,(side*1.12,0,1.43),(.242,.242,.04),'cylinder',ry,.12)
    for i in range(6):
        a=pi*i/3
        part('Fastener',pearl,(side*1.174,.20*math.cos(a),1.43+.2*math.sin(a)),(.019,)*3)
    for y in [-.71,.71]:
        x=side*.96
        part('Axle',brass,(x*.71,y,.48),(.14,.14,.34),'cylinder',ry)
        part('Tire',rubber,(x,y,.47),(.44,.44,.23),'cylinder',ry,.16)
        for radius,offset,m in [(.312,.22,pearl),(.255,.25,glass),(.176,.28,shell),(.071,.31,brass)]:
            part('Hub',m,(x+side*offset,y,.47),(radius,radius,.033),'cylinder',ry,.08)
        for n in range(20):
            a=n*pi/10
            part('Tread',rubber,(x,y-.43*math.sin(a),.47+.43*math.cos(a)),(.23,.049,.043),'box',(a,0,.1*(-1)**n),.15)
for i in range(14):
    a=pi*i/7
    part('Rivet',pearl,(.736*math.sin(a),-.86,1.5+.736*math.cos(a)),(.018,)*3)
part('Antenna',pearl,(.35,.08,2.62),(.022,.022,.27),'cylinder')
part('Signal',red,(.35,.08,2.91),(.065,)*3)
part('Mast',rubber,(.35,.08,2.43),(.115,.115,.09),'cylinder',bevel=.18)
for piece in list(scene.objects):
    if piece!=body:
        piece.parent=body
        piece.matrix_parent_inverse=body.matrix_world.inverted()
part('Base',land,(0,0,-.10),(75,75,.095),'box')
random.seed(7)
for i in range(35):
    r=random.uniform(3.6,13)
    angle=random.random()*2*pi
    size=random.uniform(.035,.33)
    part('Basalt',land,(math.sin(angle)*r,math.cos(angle)*r,-.025),(size,size*.82,size*.54),'rock',(0,0,angle))
for i in range(15):
    part('Ridge',land,(-13+i*1.22,6+random.random()*3,0),(2.8,3,random.uniform(1.2,4.3)),'rock',(0,0,i*.7))
def aim(obj,point):
    obj.rotation_euler=(Vector(point)-obj.location).to_track_quat('-Z','Y').to_euler()
def softbox(pos,color,size,power):
    bpy.ops.object.light_add(type='AREA',location=pos)
    obj=bpy.context.object
    obj.data.energy=power
    obj.data.color=color
    obj.data.size=size
    aim(obj,(0,0,1.25))
softbox((-3,-4,6),(1,.8,.57),4,860)
softbox((4,2,4),(.36,.8,1),3,1200)
softbox((-3,1,3),(.09,.47,1),2,890)
softbox((3,-3,2.4),(1,.47,.2),2,160)
bpy.ops.object.camera_add(location=(4.25,-7.3,3.17))
cam=bpy.context.object
cam.data.lens=57
aim(cam,(0,0,1.33))
scene.camera=cam
bpy.context.view_layer.update()
def backdrop(x,y,z):
    return cam.matrix_world @ Vector((x,y,-z))
moon=material('Satellite',(.15,.47,.74),0,.8,.46)
part('Dawn',moon,backdrop(4.7,5.35,21),(2.35,)*3)
for i in range(44):
    r=random.uniform(.006,.021)
    part('Star',lamp,backdrop(random.uniform(-7,7),random.uniform(3.75,7),22),(r,)*3,'rock')
bpy.ops.object.select_all(action='DESELECT')
body.select_set(True)
bpy.context.view_layer.objects.active=body
for screen in bpy.data.screens:
    for a in screen.areas:
        if a.type=='VIEW_3D':
            v=a.spaces.active
            v.region_3d.view_location=(0,0,1.35)
            v.region_3d.view_distance=6
            v.region_3d.view_rotation=cam.rotation_euler.to_quaternion()
            v.shading.color_type='MATERIAL'
scene.cycles.samples=8
scene.render.filepath='//Kora.png'
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Kora.blend'),compress=True)
scene.cycles.samples=72
bpy.ops.render.render()
bpy.data.images['Render Result'].save_render(str(out/'Kora.png'))
print('KORA_PASS',len(scene.objects))
