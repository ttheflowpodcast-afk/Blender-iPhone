"""Local derived assets travel in the .blend. No dependency on the model or its runtime."""
import json
import re
import struct
import bpy
from . import documents as io

def target(ctx, cmd, session):
    obj=ctx.active_object
    if (not obj or ctx.mode!='OBJECT' or obj.library or not session.path or
        cmd.get('target')!=obj.name or cmd.get('uid')!=obj.session_uid or
        cmd.get('document')!=str(session.path.relative_to(io.root()/'Projects')) or
        cmd.get('mutation')!=session.mutation or cmd.get('frame')!=ctx.scene.frame_current):
        raise ValueError('stale')
    return obj

def apply_map(ctx,cmd,session):
    obj=target(ctx,cmd,session)
    if obj.type!='MESH' or obj.data.library or (not obj.material_slots and obj.data.users>1):
        raise ValueError('select')
    kind=cmd.get('kind')
    if (kind,cmd.get('model'),cmd.get('version')) not in {
            ('depth','DepthAnythingV2SmallF16','2.0'), ('mask','DeepLabV3FP16','1.3')}:
        raise ValueError('model')
    if not re.fullmatch(r'[0-9A-Fa-f-]{36}\.png',cmd['name']):
        raise ValueError('invalidMap')
    path=io.inside('Inbox',cmd['name'])
    if path.stat().st_size > 3<<20:
        raise ValueError('invalidMap')
    with path.open('rb') as f:
        header=f.read(26)
    if (len(header)!=26 or header[:8]!=b'\x89PNG\r\n\x1a\n' or header[24:26]!=b'\x10\x00'
            or not all(0<n<=518 for n in struct.unpack('>II',header[16:24]))):
        raise ValueError('invalidMap')
    metadata=json.dumps({k:cmd.get(k) for k in ('model','version','kind','settings')},allow_nan=False)
    if len(metadata)>1024:
        raise ValueError('limit')
    image=bpy.data.images.load(str(path),check_existing=False)
    mat=None
    try:
        image.colorspace_settings.name='Non-Color'
        if image.size[0]*image.size[1]==0:
            raise ValueError('invalidMap')
        image.pack()
        if not image.packed_file:
            raise ValueError('invalidMap')
        image.filepath_raw='//Madar/'+path.name
        label='Relative depth' if kind=='depth' else 'Class mask'
        image.name='Madar '+label
        image['Madar']=metadata
        original=obj.active_material
        mat=original.copy() if original else bpy.data.materials.new('Madar')
        mat.name=mat.name+' · '+label
        mat.use_nodes=True
        tree=mat.node_tree
        tex=tree.nodes.new('ShaderNodeTexImage')
        tex.image=image
        tex.label=label+' · Non-Color'
        tex.location=(-650,-440)
        if kind=='depth':
            effect=tree.nodes.new('ShaderNodeDisplacement')
            effect.inputs['Scale'].default_value=0.05
            tree.links.new(tex.outputs['Color'],effect.inputs['Height'])
            output=next((n for n in tree.nodes if n.type=='OUTPUT_MATERIAL' and n.is_active_output),None)
            if output and not output.inputs['Displacement'].is_linked:
                tree.links.new(effect.outputs['Displacement'],output.inputs['Displacement'])
        else:
            effect=tree.nodes.new('ShaderNodeValToRGB')
            tree.links.new(tex.outputs['Color'],effect.inputs['Fac'])
        effect.location=(-310,-440)
        tree.nodes.active=tex
        if obj.material_slots:
            slot=obj.material_slots[obj.active_material_index]
            slot.link='OBJECT'
            slot.material=mat
        else:
            obj.data.materials.append(mat)
    except Exception:
        if mat and not mat.users:
            bpy.data.materials.remove(mat)
        if not image.users:
            bpy.data.images.remove(image)
        raise

def proposal(ctx,cmd,session):
    """No model-directed operator resolution, scripts, strings as properties or paths."""
    from .edit import edit
    from .render import image
    from mathutils import Vector
    obj=target(ctx,cmd,session)
    kind=cmd.get('action')
    amount=cmd.get('amount')
    if type(amount)!=int or not 0<=amount<=2000:
        raise ValueError('range')
    if cmd['op']=='lightPreview' and kind!='warmLight':
        raise ValueError('unsupported')
    if kind=='warmLight' and amount>=1:
        camera=ctx.scene.camera
        if not camera:
            raise ValueError('camera')
        center=obj.matrix_world.translation
        direction=center-camera.matrix_world.translation
        if direction.length<1e-5:
            raise ValueError('camera')
        scale=max(0.1,ctx.scene.unit_settings.scale_length)
        light=bpy.data.lights.new('Madar · Warm','POINT')
        added=None
        keep=False
        try:
            added=bpy.data.objects.new('Madar · Warm',light)
            ctx.scene.collection.objects.link(added)
            added.location=center+(direction.normalized()*2+Vector((0,0,1)))/scale
            light.color=(1,.52,.25)
            light.energy=amount
            ctx.view_layer.update()
            if cmd['op']=='lightPreview':
                path=io.root()/'Exports'/'light-preview.png'
                path.parent.mkdir(exist_ok=True,parents=True)
                image(ctx.scene,path,320,2)
                return dict(output=str(path))
            keep=True
        finally:
            if not keep:
                if added:
                    bpy.data.objects.remove(added,do_unlink=True)
                bpy.data.lights.remove(light)
                ctx.view_layer.update()
    elif kind=='key' and amount==0:
        edit(ctx,{'op':'key'})
    elif kind=='samples' and 1<=amount<=64 and hasattr(ctx.scene,'cycles'):
        ctx.scene.render.engine='CYCLES'
        ctx.scene.cycles.samples=amount
    elif kind=='roughness' and 0<=amount<=100 and obj.type=='MESH' and obj.active_material:
        original=obj.active_material
        tree=original.node_tree
        node=next((n for n in tree.nodes if n.type=='BSDF_PRINCIPLED'),None) if tree else None
        if not node or node.inputs['Roughness'].is_linked:
            raise ValueError('material')
        mat=original.copy()
        mat.node_tree.nodes[node.name].inputs['Roughness'].default_value=amount/100
        mat.roughness=amount/100
        slot=obj.material_slots[obj.active_material_index]
        slot.link='OBJECT'
        slot.material=mat
    elif kind=='focus' and amount==0:
        io.finished(bpy.ops.view3d.view_selected(use_all_regions=False))
        return {}
    else:
        raise ValueError('unsupported')
    return None

def texture(ctx,cmd,session):
    """Copy first, then attach the selected image to just one object slot."""
    from .actions import copy_material,assign,require
    obj=target(ctx,cmd,session)
    role=cmd.get('role')
    repeat=cmd.get('uvRepeat',1)
    require(type(repeat)==int and 1<=repeat<=32,'range')
    if repeat>1: require(obj.type=='MESH' and obj.data.uv_layers.active,'mesh')
    require(role in ('color','roughness','normal','height'),'invalidMap')
    require(re.fullmatch(r'[0-9A-Fa-f-]{36}\.png',cmd['name']),'invalidMap')
    path=io.inside("Inbox",cmd['name'])
    with path.open('rb') as file: header=file.read(26)
    require(path.stat().st_size<=16<<20 and len(header)==26 and header[:8]==b'\x89PNG\r\n\x1a\n'
            and all(0<n<=4096 for n in struct.unpack('>II',header[16:24])),'limit')
    image=bpy.data.images.load(str(path),check_existing=False)
    mat=None
    try:
        image.colorspace_settings.name='sRGB' if role=='color' else 'Non-Color'
        require(image.size[0]*image.size[1]>0,'invalidMap')
        image.pack()
        require(image.packed_file,'invalidMap')
        image.filepath_raw='//Madar/'+path.name
        mat,shader=copy_material(obj)
        tree=mat.node_tree
        tex=tree.nodes.new('ShaderNodeTexImage')
        tex.image=image
        tex.location=(-730,185)
        tex.extension='REPEAT'
        if repeat>1:
            coords=tree.nodes.new('ShaderNodeTexCoord')
            coords.location=(-1260,185)
            mapping=tree.nodes.new('ShaderNodeMapping')
            mapping.location=(-1010,185)
            mapping.inputs['Scale'].default_value=(repeat,repeat,1)
            tree.links.new(coords.outputs['UV'],mapping.inputs['Vector'])
            tree.links.new(mapping.outputs['Vector'],tex.inputs['Vector'])
        source=tex.outputs['Color']
        if role in ('normal','height'):
            effect=tree.nodes.new('ShaderNodeNormalMap' if role=='normal' else 'ShaderNodeBump')
            effect.location=(-430,-220)
            tree.links.new(source,effect.inputs['Color' if role=='normal' else 'Height'])
            source=effect.outputs['Normal']
            dest=shader.inputs['Normal']
        else: dest=shader.inputs['Base Color' if role=='color' else 'Roughness']
        tree.links.new(source,dest)
        tree.nodes.active=tex
        mat.name='Madar · '+role
        assign(obj,mat)
    except Exception:
        if mat and not mat.users:bpy.data.materials.remove(mat)
        if not image.users:bpy.data.images.remove(image)
        raise
