"""Editable RNA values and native operator dispatch. No pointer survives an undo."""
import math
import bpy
from mathutils import Matrix, Vector
from .documents import finished

MODS = {'MIRROR','SUBSURF','SOLIDIFY','ARRAY','BEVEL','BOOLEAN'}
NODES = {'ShaderNodeTexNoise','ShaderNodeValToRGB','ShaderNodeBsdfPrincipled',
         'ShaderNodeOutputMaterial','ShaderNodeTexCoord','ShaderNodeTexImage'}

def curves(obj):
    anim = obj.animation_data if obj else None
    if not anim or not anim.action or not anim.action_slot:
        return []
    return [c for layer in anim.action.layers for strip in layer.strips
            for bag in strip.channelbags if bag.slot_handle==anim.action_slot.handle
            for c in bag.fcurves]

def describe(ctx, result):
    obj=ctx.active_object
    result['mode']=ctx.mode
    result['tracks']=[dict(name=x.name,frames=sorted({round(p.co.x)
                      for c in curves(x) for p in c.keyframe_points})[:512])
                      for x in ctx.scene.objects if x.animation_data][:96]
    result['materials']=[dict(name=m.name,rgba=list(m.diffuse_color)) for m in list(bpy.data.materials)[:128]]
    if not obj:
        return
    result['mods']=[dict(name=m.name,kind=m.type,enabled=m.show_viewport) for m in obj.modifiers]
    if obj.type=='LIGHT':
        result['energy']=obj.data.energy
    mat=obj.active_material
    if not mat:
        return
    result.update(material=mat.name,rgba=list(mat.diffuse_color),
                  metal=mat.metallic,rough=mat.roughness)
    tree=mat.node_tree
    if not tree:
        return
    def ports(sockets):
        return [dict(index=i,name=s.name) for i,s in enumerate(sockets)
                if s.enabled and not s.hide][:32]
    result['nodes']=[dict(name=n.name,kind=n.bl_idname,inputs=ports(n.inputs),outputs=ports(n.outputs))
                     for n in list(tree.nodes)[:64]]
    result['links']=[dict(source=l.from_node.name,target=l.to_node.name,
                          output=list(l.from_node.outputs).index(l.from_socket),
                          input=list(l.to_node.inputs).index(l.to_socket)) for l in list(tree.links)[:128]]
    bsdf=next((n for n in tree.nodes if n.type=='BSDF_PRINCIPLED'),None)
    if bsdf:
        result.update(rgba=list(bsdf.inputs['Base Color'].default_value),
                      metal=bsdf.inputs['Metallic'].default_value,rough=bsdf.inputs['Roughness'].default_value)

def bounded(x,lo,hi):
    if not isinstance(x,(int,float)) or not lo<=x<=hi:
        raise ValueError('range')
    return x

def edit(ctx,c):
    op,obj,scene=c['op'],ctx.active_object,ctx.scene
    value=c.get('value')
    if op=='add':
        kind=c['kind']
        if kind in ('SUN','AREA','POINT','SPOT'):
            finished(bpy.ops.object.light_add(type=kind,location=(0,0,3)))
        else:
            finished({'cube':bpy.ops.mesh.primitive_cube_add,'sphere':bpy.ops.mesh.primitive_uv_sphere_add,
                      'plane':bpy.ops.mesh.primitive_plane_add,'torus':bpy.ops.mesh.primitive_torus_add}[kind]())
    elif op=='aspect':
        w,h=(1080,1920) if c['portrait'] else (1920,1080)
        scene.render.resolution_x,scene.render.resolution_y=w,h
        scene.render.pixel_aspect_x=scene.render.pixel_aspect_y=1
    elif op=='lens':
        scene.camera.data.lens=bounded(value,8,300)
    elif op=='exposure':
        scene.view_settings.exposure=bounded(value,-10,10)
    elif op=='range':
        first,last=int(c['first']),int(c['last'])
        if not 0<=first<=last<=1048574:
            raise ValueError('range')
        scene.frame_end,scene.frame_start=last,first
    elif not obj:
        raise ValueError('select')
    elif op=='light':
        obj.data.energy=bounded(value,0,1e6)
    elif op=='hide':
        obj.hide_set(not obj.hide_get())
    elif op=='duplicate':
        finished(bpy.ops.object.duplicate())
    elif op=='delete':
        finished(bpy.ops.object.delete())
    elif op=='parent':
        parent=ctx.scene.objects.get(c['name'])
        x=parent
        while x:
            if x==obj:
                raise ValueError('cycle')
            x=x.parent
        world=obj.matrix_world.copy()
        obj.parent=parent
        obj.matrix_parent_inverse=parent.matrix_world.inverted() if parent else Matrix.Identity(4)
        obj.matrix_world=world
    elif op=='edit':
        finished(bpy.ops.object.mode_set(mode='EDIT' if ctx.mode=='OBJECT' else 'OBJECT'))
    elif op=='mesh':
        if ctx.mode!='EDIT_MESH':
            raise ValueError("edit")
        kind=c['kind']
        if kind in {'VERT','EDGE','FACE'}:
            finished(bpy.ops.mesh.select_mode(type=kind))
        elif kind=='extrude':
            finished(bpy.ops.mesh.extrude_region_move(TRANSFORM_OT_translate={'value':(0,0,bounded(value,-10,10))}))
        elif kind=='inset':
            finished(bpy.ops.mesh.inset(thickness=bounded(value,0,10)))
        elif kind=='bevel':
            finished(bpy.ops.mesh.bevel(offset=bounded(value,0,10),segments=int(bounded(c['segments'],1,16))))
        elif kind=='all':
            finished(bpy.ops.mesh.select_all(action='SELECT'))
        elif kind=='normals':
            finished(bpy.ops.mesh.normals_make_consistent())
        elif kind=='merge':
            finished(bpy.ops.mesh.remove_doubles())
        elif kind=='unwrap':
            finished(bpy.ops.uv.smart_project())
        elif kind=='split':
            finished(bpy.ops.mesh.subdivide(number_cuts=1))
        else:
            raise ValueError('mesh')
    elif op=='modifier':
        kind=c['kind']
        if obj.type!='MESH' or kind not in MODS:
            raise ValueError("mesh")
        operand=None
        if kind=='BOOLEAN':
            operand=scene.objects[c['name']]
            if operand==obj or operand.type!='MESH':
                raise ValueError('mesh')
        m=obj.modifiers.new(kind.title(),kind)
        if operand:
            m.object=operand
        if kind=='BEVEL':
            m.width=.04
            m.segments=3
    elif op=='modEdit':
        m=obj.modifiers[c['name']]
        if c['kind']=='toggle':
            m.show_viewport=not m.show_viewport
        else:
            finished({'up':bpy.ops.object.modifier_move_up,'down':bpy.ops.object.modifier_move_down,
                      'apply':bpy.ops.object.modifier_apply,'remove':bpy.ops.object.modifier_remove}[c['kind']](modifier=m.name))
    elif op in ('material','assign','newMaterial'):
        if obj.type!='MESH':
            raise ValueError('mesh')
        if op=='assign':
            mat=bpy.data.materials[c['name']]
        elif op=='newMaterial' or not obj.active_material:
            mat=bpy.data.materials.new('Madar')
            mat.use_nodes=True
        else:
            mat=obj.active_material
        if not obj.data.materials:
            obj.data.materials.append(mat)
        else:
            obj.active_material=mat
        if op=='material':
            field=c['kind']
            bsdf=next((n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None)
            if not bsdf or bsdf.inputs[field].is_linked:
                raise ValueError('linked')
            if field=='Base Color':
                val=tuple(bounded(x,0,1) for x in c['rgba'])
                mat.diffuse_color=val
            else:
                val=bounded(value,0,1)
                setattr(mat,{'Metallic':'metallic','Roughness':'roughness'}[field],val)
            bsdf.inputs[field].default_value=val
        ctx.space_data.shading.color_type='MATERIAL'
    elif op in ('node','connect','disconnect'):
        tree=obj.active_material.node_tree
        if op=='node':
            if c['kind'] not in NODES:
                raise ValueError("node")
            n=tree.nodes.new(c['kind'])
            n.location=(min(x.location.x for x in tree.nodes)-300,0)
        else:
            dest=tree.nodes[c['target']].inputs[c['input']]
            if op=='disconnect':
                for link in list(dest.links):
                    tree.links.remove(link)
            else:
                src=tree.nodes[c['source']].outputs[c['output']]
                if not dest.enabled or not src.enabled or dest.node==src.node or dest.is_linked:
                    raise ValueError('linked')
                tree.links.new(src,dest)
    elif op=='key':
        rotation={'QUATERNION':'rotation_quaternion','AXIS_ANGLE':'rotation_axis_angle'}.get(obj.rotation_mode,'rotation_euler')
        for prop in ('location',rotation,'scale'):
            obj.keyframe_insert(data_path=prop)
    elif op in ('shiftKey','interpolation'):
        current=scene.frame_current
        data=curves(obj)
        pts=[(f,p) for f in data for p in f.keyframe_points if abs(p.co.x-current)<.001]
        if not pts:
            raise ValueError("key")
        if op=='shiftKey':
            goal=int(bounded(value,scene.frame_start,scene.frame_end))
            if any(abs(p.co.x-goal)<.001 for f in data for p in f.keyframe_points):
                raise ValueError("occupied")
            for f,p in pts:
                p.co_ui.x=goal
        else:
            for f,p in pts:
                p.interpolation=c['kind']
        for f in data:
            f.update()
        scene.frame_set(goal if op=='shiftKey' else current)
    else:
        raise ValueError('unknown')
