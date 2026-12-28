import bpy
from pathlib import Path
import sys
assert bpy.app.version[:2] == (5,2)
assert 'phone_studio' in sys.modules
assert hasattr(bpy.types, 'VIEW3D_PT_phone_studio')
assert bpy.ops.ed.undo_push(message='Initial')=={'FINISHED'}
obj=bpy.context.active_object
assert bpy.ops.studio.quick(command='key')=={'FINISHED'}
assert obj.animation_data.action
assert bpy.ops.studio.quick(command='camera')=={'FINISHED'}
assert abs((obj.matrix_world.translation-bpy.context.scene.camera.matrix_world.translation).length-2)<0.001
print('Studio panel registered, location key and camera distance passed')
