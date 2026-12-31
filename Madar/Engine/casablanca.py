"""Disposable 30s blocking fixture. Procedural placeholders, no downloaded models."""
import bpy
import math
import random
from mathutils import Vector
from .documents import finished

CUTS=[1,97,193,289,385,529,649]
def layout(ctx):
    s=ctx.scene
    s.frame_start,s.frame_end,s.render.fps,s.render.fps_base=1,720,24,1.
    s.render.resolution_x,s.render.resolution_y,s.render.resolution_percentage=1920,1080,100
    s.render.engine='CYCLES'
    s.cycles.samples=4
    s.cycles.use_denoising=False
    s.frame_set(1)
    for f,title in zip(CUTS,['Coast','Arcade','Pier','Leap','Impact','Below','Return']):
        s.timeline_markers.new(title,frame=f)
    mats={}
    def material(key,rgb,glow=0):
        m=mats[key]=bpy.data.materials.new(key)
        m.diffuse_color=(*rgb,1)
        m.use_nodes=True
        n=m.node_tree.nodes.get('Principled BSDF')
        n.inputs['Base Color'].default_value=(*rgb,1)
        n.inputs['Roughness'].default_value=.65
        if glow:
            n.inputs['Emission Color'].default_value=(*rgb,1)
            n.inputs['Emission Strength'].default_value=glow
        return m
    for key,rgb in [('Ivory',(.93,.76,.54)),('Rose',(.57,.22,.14)),('Sand',(.53,.33,.21)),
                    ('Slate',(.024,.052,.086)),('Teal',(.02,.32,.34)),('Tangerine',(.97,.17,.018)),
                    ('Pearl',(.63,.96,.94)),('Indigo',(.025,.12,.35)),('Water',(.018,.22,.29))]:
        material(key,rgb)
    material('Dusk',(1,.34,.06),3)
    s.world=bpy.data.worlds.new('Atlantic dusk')
    s.world.use_nodes=True
    bg=s.world.node_tree.nodes.get('Background')
    bg.inputs['Color'].default_value=(.96,.44,.29,1)
    bg.inputs['Strength'].default_value=.85
    bpy.data.objects.remove(s.objects['Light'],do_unlink=True)
    base=s.objects['Cube']
    unit=base.data
    meshes={}
    def form(name,kind,loc,scale,palette,parent=None):
        key=kind,palette
        if key not in meshes:
            if kind=='box': mesh=unit.copy()
            else:
                import bmesh
                bm=bmesh.new()
                bmesh.ops.create_icosphere(bm,subdivisions=2,radius=1)
                mesh=bpy.data.meshes.new('facets')
                bm.to_mesh(mesh)
                bm.free()
                for p in mesh.polygons: p.use_smooth=True
            mesh.materials.clear()
            mesh.materials.append(mats[palette])
            meshes[key]=mesh
        ob=bpy.data.objects.new(name,meshes[key])
        s.collection.objects.link(ob)
        ob.parent=parent
        ob.location,ob.scale=loc,scale
        return ob
    def root(name):
        ob=bpy.data.objects.new(name,None)
        s.collection.objects.link(ob)
        return ob
    def light(name,kind,loc,watts,tint):
        lamp=bpy.data.lights.new(name,kind)
        ob=bpy.data.objects.new(name,lamp)
        s.collection.objects.link(ob)
        ob.location=loc
        lamp.energy=watts
        lamp.color=tint
        return ob
    sun=light('West sun','SUN',(4,10,6),3.5,(1,.61,.32))
    sun.rotation_euler=(.85,-.35,.05)
    sun.data.angle=.16
    light('Sea fill','POINT',(6,-3,3),640,(.58,.82,1))
    light('Below','POINT',(9,1,-2),1100,(.12,.83,1))
    form('Sun','sphere',(15,50,5),(4,1,4),'Dusk')
    form('Sandstone pier','box',(-10,0,.17),(11,3,1),'Sand')
    form('Corniche','box',(-8,-5,.34),(7,35,.68),'Ivory')
    form('West wall','box',(-1.1,0,.66),(.18,40,.65),'Rose')
    sea=form('Atlantic','box',(12,0,-.024),(13,62,.024),'Water')
    water=mats['Water'].node_tree
    shader=water.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value=.22
    noise=water.nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value=110
    bump=water.nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value=.28
    bump.inputs['Distance'].default_value=.11
    water.links.new(noise.outputs['Fac'],bump.inputs['Height'])
    water.links.new(bump.outputs['Normal'],shader.inputs['Normal'])
    rng=random.Random(719)
    for idx in range(21):
        y=idx*2.2-16
        h=rng.uniform(2,6)
        form('Medina','box',(-8,y,h/2+1),(2,1.02,h/2),rng.choice(['Ivory','Sand','Rose']))
        form('Roof','box',(-8,y,h+1),(2.1,1.06,.10),'Ivory')
        for floor in range(int(h//1.3)):
            for side in (-.43,.43):
                form('Shutters','box',(-5.986,y+side,1.75+1.25*floor),(.04,.19,.34),'Teal')
        if idx%2==0 and abs(y)>3:
            form('Post','box',(-1.5,y,2.3),(.038,.038,1.25),'Slate')
            form('Beacon','sphere',(-1.5,y,3.65),(.16,)*3,'Dusk')
    for x in range(9):
        form('Breakwater','sphere',(x-1,20,.1),(1.2,1.5,rng.uniform(.2,1.6)),'Slate')
    for i in range(64):
        form('Glint','box',(rng.uniform(5,18),rng.uniform(3,27),.006),(rng.uniform(.05,.7),.015,.003),'Pearl')
    bpy.data.objects.remove(base,do_unlink=True)
    hero=root('Proxy · diver')
    form('Jacket','sphere',(0,0,.23),(.23,.25,.39),'Tangerine',hero)
    form('Helmet','sphere',(0,0,.77),(.22,.22,.24),'Ivory',hero)
    form('Visor','sphere',(.14,0,.78),(.13,.225,.11),'Slate',hero)
    limbs=[]
    for side in (-1,1):
        for label,z,sidegap,size,shade in [('Leg',-.33,.125,.40,'Indigo'),('Arm',.15,.32,.35,'Ivory')]:
            limb=form(label,'sphere',(0,side*sidegap,z),(.10,.10,size),shade,hero)
            limbs.append((limb,side,label))
    def key(obj,frame,loc):
        obj.location=loc
        obj.keyframe_insert(data_path='location',frame=frame)
    for f,x in [(1,-3),(193,-2.2),(289,.3)]:key(hero,f,(x,0,1.96))
    for f in range(289,386,4):
        t=(f-289)/96
        key(hero,f,(.3+5.7*t,0,1.96+6*t-8*t*t))
        hero.rotation_euler.y=t*2.72
        hero.keyframe_insert(data_path='rotation_euler',frame=f)
        for limb,side,label in limbs:
            limb.rotation_euler.y=(1.9 if label=='Arm' else .28)*math.sin(t*math.pi)+side*.3
            limb.keyframe_insert(data_path='rotation_euler',frame=f)
    key(hero,428,(7,0,-2.1))
    key(hero,529,(7.8,0,-2.3))
    fish=root('Proxy · fish')
    form('Fish','sphere',(0,0,0),(.7,.18,.25),'Tangerine',fish)
    for side in (-1,1):
        form('Eye','sphere',(.42,.123*side,.09),(.058,)*3,'Slate',fish)
        fin=form('Fin','sphere',(-.65,0,.12*side),(.27,.09,.105),'Ivory',fish)
        fin.rotation_euler.y=side*.7
    for f,pos in [(1,(7.7,0,-2.3)),(529,(7.7,0,-2.3)),(649,(10,1,-1.6)),(720,(14,2,-.8))]:key(fish,f,pos)
    for ob,scale in ((hero,(1,.001)),(fish,(.001,1))):
        for f,factor in zip((510,546),scale):
            ob.scale=(factor,)*3
            ob.keyframe_insert(data_path='scale',frame=f)
    for i in range(18):
        a=i*math.tau/18
        p=form('Spray','sphere',(6,0,0),(.1,)*3,'Pearl')
        for f,r,z in [(380,0,-.45),(389,.65,.38+rng.random()),(406,1.3,-.24)]:
            key(p,f,(6+math.cos(a)*r,math.sin(a)*r,z))
    for i in range(24):
        form('Bubble','sphere',(rng.uniform(6,15),rng.uniform(-1,3),rng.uniform(-4,-.4)),(.035,)*3,'Pearl')
    camera=s.camera
    camera.data.lens=32
    def view(f,pos,aim):
        key(camera,f,pos)
        camera.rotation_euler=(Vector(aim)-camera.location).to_track_quat('-Z','Y').to_euler()
        camera.keyframe_insert(data_path='rotation_euler',frame=f)
    for f,pos,aim in [(1,(15,-20,10),(-2,5,2)),(96,(10,-13,6),(-2,4,2)),(97,(2,-12,3),(-5,3,2.8)),
            (192,(2,-8,2.7),(-4,1,2.2)),(193,(2,-5,2.6),(-2,0,2.1)),(288,(3,-5,2.7),(0,0,2.1)),
            (289,(3,-9,3),(3,0,2.1)),(384,(4,-9,2),(4,0,1.9)),(385,(9,-5,1.5),(6,0,.45)),
            (420,(8,-5,.8),(6,0,0)),(421,(7,-5,-1.6),(7,0,-2)),(528,(7,-3,-2),(7.8,0,-2.2)),
            (529,(7.3,-2.3,-2.1),(7.7,0,-2.3)),(648,(10,-3,-1.3),(10,1,-1.6)),(649,(14,-7,-2),(11,1,-1.5)),(720,(14,-2,-.5),(14,2,-.8))]:
        view(f,pos,aim)
    from .edit import curves
    for c in curves(camera):
        for k in c.keyframe_points:k.interpolation='LINEAR'
    s.frame_set(1)
    ctx.view_layer.update()
