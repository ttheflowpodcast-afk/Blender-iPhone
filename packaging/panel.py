"""Studio tools for the Blender 5.2 viewport, without a native bridge."""
import bpy
from . import actions

class STUDIO_OT_quick(bpy.types.Operator):
    bl_idname = 'studio.quick'
    bl_label = 'Studio'
    command: bpy.props.EnumProperty(items=[
        ('camera', 'Camera', 'Place a new camera two meters from the active object'),
        ('key', 'Key', 'Insert a location keyframe'),
    ])

    @classmethod
    def poll(cls, context):
        return context.mode == 'OBJECT' and context.active_object is not None

    def execute(self, context):
        try:
            actions.execute(dict(op=self.command, meters=2))
        except Exception as error:
            self.report({'ERROR'}, str(error))
            return {'CANCELLED'}
        return {'FINISHED'}

class VIEW3D_PT_phone_studio(bpy.types.Panel):
    bl_label = "Studio"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_category = 'Studio'

    def draw(self, context):
        col = self.layout.column(align=True)
        col.scale_y = 1.75
        col.operator_context = 'EXEC_DEFAULT'
        row = col.row(align=True)
        row.operator('ed.undo', text='Undo', icon='LOOP_BACK')
        row.operator('ed.redo', text='Redo', icon='LOOP_FORWARDS')
        if context.mode in {'OBJECT','EDIT_MESH'}:
            row = col.row(align=True)
            row.operator('mesh.primitive_cube_add', text='Cube', icon='MESH_CUBE')
            row.operator('mesh.primitive_uv_sphere_add', text='Sphere', icon='MESH_UVSPHERE')
            col.operator('object.editmode_toggle', text='Toggle Edit Mode')
        if context.mode == 'EDIT_MESH':
            col.operator('mesh.subdivide', text='Subdivide').number_cuts = 1
        if context.mode == 'OBJECT':
            row = col.row(align=True)
            row.operator('object.hide_view_set', text='Isolate').unselected = True
            row.operator('object.hide_view_clear', text='Reveal')
            col.separator()
            col.prop(context.scene, 'frame_current', text='Frame')
            col.operator('studio.quick', text='Key Location', icon='KEY_HLT').command = 'key'
            col.operator('studio.quick', text='Camera at 2 m', icon='CAMERA_DATA').command = 'camera'
            if context.active_object:
                col.prop(context.active_object, 'location', text='Location')

def header(self, context):
    self.layout.popover(panel='VIEW3D_PT_phone_studio', text='Studio')

def register():
    bpy.utils.register_class(STUDIO_OT_quick)
    bpy.utils.register_class(VIEW3D_PT_phone_studio)
    bpy.types.VIEW3D_HT_header.append(header)

def unregister():
    bpy.types.VIEW3D_HT_header.remove(header)
    bpy.utils.unregister_class(VIEW3D_PT_phone_studio)
    bpy.utils.unregister_class(STUDIO_OT_quick)
