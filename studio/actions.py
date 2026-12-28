"""All scene access belongs to the Blender event loop."""
import math
from pathlib import Path
import bpy
from mathutils import Vector, Quaternion

def checked(result):
    if 'FINISHED' not in result:
        raise RuntimeError('Blender refused this operation')

def number(value,limit=100000):
    if type(value) not in (int,float) or not math.isfinite(value) or abs(value)>limit:
        raise ValueError('Out of range')
    return value

def scene_info():
    active = bpy.context.active_object
    return dict(active=active.name if active else '', frame=bpy.context.scene.frame_current,
                objects=[o.name for o in list(bpy.context.scene.objects)[:256]],
                missing=[Path(s).name for s in bpy.utils.blend_paths(absolute=True)
                         if s and not Path(s).exists()][:32])

class STUDIO_OT_translate(bpy.types.Operator):
    bl_idname = 'studio.translate'
    bl_label = 'Studio Move'
    bl_options = {'REGISTER','UNDO'}
    delta: bpy.props.FloatVectorProperty(size=3,subtype='TRANSLATION')
    def execute(self,context):
        if context.object is None or context.mode!='OBJECT':
            return {'CANCELLED'}
        context.object.location += Vector(self.delta)
        context.view_layer.update()
        return {'FINISHED'}

def execute(cmd):
    op = cmd['op']
    obj = bpy.context.active_object
    scene = bpy.context.scene
    if op == 'inspect':
        return scene_info()
    if op == 'select':
        target = bpy.context.view_layer.objects.get(cmd['name'])
        if target is None or bpy.context.mode != 'OBJECT':
            raise ValueError('Unavailable object')
        checked(bpy.ops.object.select_all(action='DESELECT'))
        target.hide_set(False)
        target.select_set(True)
        bpy.context.view_layer.objects.active = target
    elif op == 'move':
        delta = [0.,0.,0.]
        delta[['X','Y','Z'].index(cmd['axis'])] = number(cmd['value'])
        checked(bpy.ops.studio.translate(delta=delta))
    elif op == 'cube':
        checked(bpy.ops.mesh.primitive_cube_add())
    elif op == 'sphere':
        checked(bpy.ops.mesh.primitive_uv_sphere_add())
    elif op == 'edit':
        checked(bpy.ops.object.editmode_toggle())
    elif op == 'subdivide':
        checked(bpy.ops.mesh.subdivide(number_cuts=1))
    elif op == 'hide':
        checked(bpy.ops.object.hide_view_set(unselected=False))
    elif op == 'isolate':
        checked(bpy.ops.object.hide_view_set(unselected=True))
    elif op == 'reveal':
        checked(bpy.ops.object.hide_view_clear())
    elif op == 'undo':
        checked(bpy.ops.ed.undo())
    elif op == 'redo':
        checked(bpy.ops.ed.redo())
    elif op == 'frame':
        scene.frame_set(int(number(cmd['value'],1048574)))
    elif op == 'key':
        if not obj:
            raise ValueError('Select object')
        obj.keyframe_insert(data_path='location')
        checked(bpy.ops.ed.undo_push(message='Key Location'))
    elif op == 'material':
        if not obj or obj.type!='MESH':
            raise ValueError('Select mesh')
        color = cmd['rgba']
        if len(color)!=4 or any(not 0 <= number(c) <= 1 for c in color):
            raise ValueError('RGBA')
        mat = bpy.data.materials.new('Studio')
        mat.diffuse_color = color
        shader = next(node for node in mat.node_tree.nodes if node.type=='BSDF_PRINCIPLED')
        shader.inputs['Base Color'].default_value = color
        shader.inputs['Roughness'].default_value = .26
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        checked(bpy.ops.ed.undo_push(message='Studio Material'))
    elif op == 'camera':
        units = scene.unit_settings.scale_length
        if not obj or units <= 0 or not 0 < number(cmd['meters']) <= 1000:
            raise ValueError('Select a subject and distance')
        origin = obj.matrix_world.translation.copy()
        point = origin + Vector((0,-cmd['meters']/units,0))
        camera = bpy.data.cameras.new('Studio Camera')
        take = bpy.data.objects.new('Studio Camera',camera)
        scene.collection.objects.link(take)
        take.location = point
        take.rotation_mode = 'QUATERNION'
        take.rotation_quaternion = (origin-point).to_track_quat('-Z','Y')
        scene.camera = take
        bpy.context.view_layer.update()
        checked(bpy.ops.ed.undo_push(message='Studio Camera'))
    elif op == 'take':
        keys = cmd['keys']
        if not scene.camera or not 1 <= len(keys) <= 3600:
            raise ValueError('Missing camera or invalid take')
        for row in keys:
            if len(row)!=8 or any(not math.isfinite(number(v)) for v in row):
                raise ValueError('Pose')
            if abs(Quaternion(row[4:]).magnitude-1)>0.001:
                raise ValueError('Quaternion')
        take = scene.camera.copy()
        take.data = scene.camera.data.copy()
        take.animation_data_clear()
        take.parent = None
        take.constraints.clear()
        take.name = 'Studio Take'
        take.rotation_mode = 'QUATERNION'
        scene.collection.objects.link(take)
        for frame,x,y,z,w,i,j,k in keys:
            take.location = (x,y,z)
            take.rotation_quaternion = (w,i,j,k)
            for prop in ('location','rotation_quaternion'):
                take.keyframe_insert(data_path=prop,frame=frame)
        scene.camera = take
        checked(bpy.ops.ed.undo_push(message='Studio Take'))
    else:
        raise ValueError('Unknown command')
    return scene_info()

def save(path,copy=True):
    if path.exists():
        raise FileExistsError(path.name)
    checked(bpy.ops.wm.save_as_mainfile(filepath=str(path),copy=copy,relative_remap=True,check_existing=False))

def open_project(path):
    checked(bpy.ops.wm.open_mainfile(filepath=str(path),load_ui=False,use_scripts=False))

def preview(path,samples=4,size=320,denoise=False):
    if path.exists():
        raise FileExistsError(path.name)
    scene = bpy.context.scene
    render = scene.render
    cycles = scene.cycles
    if size is None:
        # Preserve the camera gate and keep the preview small on a phone.
        scale = min(1, 320 / max(render.resolution_x, render.resolution_y))
        width, height = (max(4, round(side * scale))
                         for side in (render.resolution_x, render.resolution_y))
    else:
        width = height = size
    settings = [(render,'engine','CYCLES'),(render,'filepath',str(path)),
                (render,'resolution_percentage',100),(render,'resolution_x',width),
                (render,'resolution_y',height),(render.image_settings,'file_format','PNG'),
                (cycles,'samples',samples),(cycles,'device','CPU'),(cycles,'seed',7),
                (cycles,'use_adaptive_sampling',False),(cycles,'use_denoising',denoise),
                (render,'use_sequencer',False),(render,'use_compositing',False)]
    original = [(o,k,getattr(o,k)) for o,k,v in settings]
    try:
        for o,k,v in settings:
            setattr(o,k,v)
        checked(bpy.ops.render.render(write_still=True))
    finally:
        for o,k,v in reversed(original):
            setattr(o,k,v)
