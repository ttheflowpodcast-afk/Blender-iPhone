"""Only invoked under runtime.tick's main thread window/area/region override."""
import math
from uuid import uuid4
import bpy
from mathutils import Vector
from . import edit, render, documents as io

def require(ok,code='unsupported'):
    if not ok: raise ValueError(code)

def editable(o):
    require(o and not o.library and not o.override_library,'select')
    return o

def checkpoint(session):
    # Separate copy, never replaces the user's recovery point.
    require(session.path,'storage')
    return io.save_copy(session.path,'Safety-'+uuid4().hex[:12]+'.blend')

def copy_material(o):
    require(editable(o).type=='MESH' and not o.data.library,'mesh')
    require(o.material_slots or o.data.users==1,'linked')
    mat=o.active_material.copy() if o.active_material else bpy.data.materials.new("Madar")
    mat.use_nodes=True
    bsdf=next((n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None)
    if not bsdf:
        bpy.data.materials.remove(mat)
        raise ValueError('material')
    return mat,bsdf

def assign(o,mat):
    if o.material_slots:
        slot=o.material_slots[o.active_material_index]
        slot.link='OBJECT'
        slot.material=mat
    else: o.data.materials.append(mat)

def color(a): return tuple(a[k] for k in 'rgb')

def warm(ctx,kind,watts):
    obj=editable(ctx.active_object)
    camera=ctx.scene.camera
    require(camera and obj!=camera,'camera')
    center=obj.matrix_world.translation
    direction=center-camera.matrix_world.translation
    require(direction.length>.001,'camera')
    light=bpy.data.lights.new('Madar Rim',kind)
    added=bpy.data.objects.new('Madar Rim',light)
    ctx.scene.collection.objects.link(added)
    added.location=center+(direction.normalized()*2+Vector((0,0,1)))/ctx.scene.unit_settings.scale_length
    added.rotation_euler=(center-added.location).to_track_quat('-Z','Y').to_euler()
    light.color=(1,.52,.25)
    light.energy=watts
    return added

def plan_data(ctx,steps):
    s=ctx.scene
    o=editable(ctx.active_object)
    require(ctx.mode=='OBJECT' and o!=s.camera,'select')
    require(s.camera and not s.camera.library,'camera')
    actions={v['action']:v['amount'] for v in steps}
    require(len(actions)==len(steps),'conflict')
    end=s.frame_current
    goal=None
    if 'warm' in actions: require(1<=actions['warm']<=2000,'range')
    if 'roughness' in actions:
        require(actions['roughness']<=100 and o.type=='MESH' and o.active_material,'material')
        tree=o.active_material.node_tree
        shader=next((n for n in tree.nodes if n.type=='BSDF_PRINCIPLED'),None) if tree else None
        require(shader and not shader.inputs['Roughness'].is_linked,'linked')
    if 'dolly' in actions:
        seconds=actions['dolly']
        require(.1<=seconds<=30,'range')
        end+=round(seconds*s.render.fps/s.render.fps_base)
        require(s.frame_current<end<=s.frame_end,'range')
        camera=s.camera
        require(not camera.parent and not camera.constraints and not camera.animation_data,'occupied')
        distance=(camera.location-o.matrix_world.translation).length
        radius=max(.02,o.dimensions.length*.5)
        require(distance>radius+.05,'camera')
        goal=camera.location+camera.rotation_euler.to_quaternion() @ Vector((0,0,-min(.12*distance,.5*(distance-radius))))
    return actions,end,goal

def plan(ctx,steps,test):
    actions,end,goal=plan_data(ctx,steps)
    s,o=ctx.scene,ctx.active_object
    camera=s.camera
    start=s.frame_current
    old=camera.location.copy()
    lamp=mat=None
    slot=o.material_slots[o.active_material_index] if o.material_slots else None
    link=slot.link if slot else None
    original=o.active_material
    keep=False
    outputs=[]
    try:
        if 'warm' in actions: lamp=warm(ctx,'POINT',actions['warm'])
        if 'roughness' in actions:
            mat,node=copy_material(o)
            node.inputs['Roughness'].default_value=mat.roughness=actions['roughness']/100
            assign(o,mat)
        if test:
            for frame in (start,end):
                s.frame_set(frame)
                if goal is not None and frame==end: camera.location=goal
                ctx.view_layer.update()
                outputs.append(preview(s))
        else:
            if goal is not None:
                require(camera.keyframe_insert(data_path='location',frame=start),'key')
                camera.location=goal
                require(camera.keyframe_insert(data_path='location',frame=end),'key')
                for curve in edit.curves(camera):
                    for p in curve.keyframe_points:
                        p.interpolation='BEZIER'
                        p.handle_left_type=p.handle_right_type='AUTO_CLAMPED'
                s.frame_set(start)
            keep=True
    finally:
        if not keep:
            if goal is not None:
                if not test: camera.animation_data_clear()
                camera.location=old
            if mat:
                if slot:
                    slot.material=original
                    slot.link=link
                if not mat.users: bpy.data.materials.remove(mat)
            if lamp:
                data=lamp.data
                bpy.data.objects.remove(lamp,do_unlink=True)
                bpy.data.lights.remove(data)
            s.frame_set(start)
            ctx.view_layer.update()
    return dict(start=start,end=end,steps=steps),outputs

def preview(scene):
    folder=io.root()/'Exports'/'Review'
    folder.mkdir(parents=True,exist_ok=True)
    path=folder/(uuid4().hex+'.png')
    render.image(scene,path,320,1)
    return path.name

def apply(session,ctx,key,a):
    from .session import select,frame_camera
    o,s=ctx.active_object,ctx.scene
    require(ctx.mode=='OBJECT' or key=='mesh_edit','mode')
    if key=='light_set': warm(ctx,a['kind'],a['watts'])
    elif key=='material_set':
        mat,node=copy_material(o)
        try:
            for name in ('Roughness','Metallic','Base Color'):
                require(not node.inputs[name].is_linked,'linked')
            node.inputs['Base Color'].default_value=mat.diffuse_color=(*color(a),1)
            node.inputs['Roughness'].default_value=mat.roughness=a['roughness']
            node.inputs['Metallic'].default_value=mat.metallic=a['metallic']
            assign(o,mat)
        finally:
            if not mat.users: bpy.data.materials.remove(mat)
    elif key=='object_create': edit.edit(ctx,dict(op='add',kind=a['kind']))
    elif key=='object_select':
        obj=next((obj for obj in ctx.view_layer.objects if obj.session_uid==a['uid']),None)
        require(obj and not obj.hide_select and obj.visible_get(),'select')
        select(ctx,obj)
        return
    elif key=='transform':
        session.apply(ctx,dict(op='transform',rev=session.epoch,tool=a['tool'],axis=a['axis'],value=a['value']))
        return
    elif key=='duplicate':
        obj=editable(o).copy()
        if not a['linked'] and obj.data: obj.data=obj.data.copy()
        ctx.collection.objects.link(obj)
        select(ctx,obj)
    elif key=='delete':
        require(len(o.users_scene)==1 and o!=s.camera,'linked') if o else require(False,'select')
        bpy.data.objects.remove(editable(o),do_unlink=True)
    elif key=='collection':
        c=bpy.data.collections.new(a['label']) if editable(o) else None
        s.collection.children.link(c)
        c.objects.link(o)
    elif key=='modifier':
        require(editable(o).type=='MESH' and len(o.modifiers)<8 and len(o.data.vertices)*a['copies']<500000,'limit')
        edit.edit(ctx,dict(op='modifier',kind=a['kind']))
        if a['kind']=='ARRAY': o.modifiers[-1].count=a['copies']
    elif key=='mesh_edit':
        require(editable(o).type=='MESH' and not o.data.library and o.data.users==1 and len(ctx.selected_objects)==1,'mesh')
        kind=a['kind']
        if kind in ('enter','exit'):
            require((ctx.mode=='OBJECT')==(kind=='enter'),'mode')
            edit.edit(ctx,dict(op='edit'))
        else:
            require(kind!='split' or len(o.data.vertices)<100000,'limit')
            edit.edit(ctx,dict(op='mesh',kind=kind))
    elif key=='world':
        world=s.world.copy() if s.world else bpy.data.worlds.new('Madar Sky')
        world.use_nodes=True
        bg=next((n for n in world.node_tree.nodes if n.type=='BACKGROUND'),None)
        require(bg and not bg.inputs[0].is_linked and not bg.inputs[1].is_linked,'linked')
        bg.inputs[0].default_value=(*color(a),1)
        bg.inputs[1].default_value=a['strength']
        s.world=world
    elif key=='camera_set':
        if a['create']: frame_camera(ctx)
        cam=editable(s.camera)
        require(cam.data and not cam.data.library and not cam.data.animation_data,'camera')
        if cam.data.users>1: cam.data=cam.data.copy()
        cam.data.lens=a['lens']
        cam.data.dof.use_dof=a['focus']>0
        if a['focus']>0:
            cam.data.dof.focus_object=None
            cam.data.dof.focus_distance=a['focus']/s.unit_settings.scale_length
    elif key=='camera_path': plan(ctx,[dict(action='dolly',amount=a['seconds'])],False)
    elif key=='timeline_set':
        edit.edit(ctx,dict(op='range',first=a['first'],last=a['last']))
        s.render.fps,s.render.fps_base=a['fps'],1
    elif key=='shot_markers':
        frames=a['frames']
        require(len(set(frames))==len(frames) and not set(frames).intersection(m.frame for m in s.timeline_markers),'occupied')
        require(all(s.frame_start<=n<=s.frame_end for n in frames),'range')
        for i,f in enumerate(frames): s.timeline_markers.new('Shot %02d'%(i+1),frame=f)
    elif key=='keyframes':
        require(not any(abs(p.co.x-s.frame_current)<.001 for c in edit.curves(editable(o)) for p in c.keyframe_points),'occupied')
        edit.edit(ctx,dict(op='key'))
    elif key=='animation_curves':
        editable(o)
        edit.edit(ctx,dict(op='interpolation',kind=a['kind']))
    elif key=='shape_key':
        require(editable(o).type=='MESH' and o.data.users==1 and not o.data.library and o.data.shape_keys,'mesh')
        keys=o.data.shape_keys.key_blocks
        require(a['index']<len(keys) and not o.data.shape_keys.animation_data,'occupied')
        k=keys[a['index']]
        k.value=a['value']
        k.keyframe_insert(data_path='value')
    elif key=='bone_pose':
        require(editable(o).type=='ARMATURE' and len(o.pose.bones)>a['index'] and not o.animation_data,'occupied')
        bone=o.pose.bones[a['index']]
        require(bone.rotation_mode=='XYZ' and not bone.constraints,'unsupported')
        bone.rotation_euler=[math.radians(a[j]) for j in 'xyz']
        bone.keyframe_insert(data_path='rotation_euler')
    elif key=='render_configure':
        for owner,attr,v in render.settings(s,a['engine'],a['samples']): setattr(owner,attr,v)
    elif key=='frame_set':
        require(s.frame_start<=a['frame']<=s.frame_end,'range')
        s.frame_set(a['frame'])
        return
    elif key in ('undo','redo'):
        session.apply(ctx,dict(op=key,rev=session.epoch))
        return
    elif key=='casablanca_layout':
        from .casablanca import layout
        require(getattr(session,'fresh',None)==(session.epoch,session.mutation) and not session.dirty and session.path and len(s.objects)==3 and set(s.objects.keys())=={'Camera','Cube','Light'},'conflict')
        checkpoint(session)
        layout(ctx)
    else: raise ValueError('unsupported')
    commit(session,ctx,key)

def commit(session,ctx,key):
    ctx.view_layer.update()
    io.finished(bpy.ops.ed.undo_push(message='Madar '+key))
    session.dirty=True
    session.mutation+=1
