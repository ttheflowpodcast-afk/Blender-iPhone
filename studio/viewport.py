"""Phone-specific viewport on the Blender event loop. No external scene renderer."""
import math

import bpy
from bpy_extras.view3d_utils import region_2d_to_origin_3d, region_2d_to_vector_3d
from mathutils import Quaternion, Vector

from .actions import checked, number


def active_view():
    windows = bpy.context.window_manager.windows
    if not windows:
        return None
    window = windows[0]
    area = max((a for a in window.screen.areas if a.type == 'VIEW_3D'),
               key=lambda a: a.width * a.height, default=None)
    if area is None:
        return None
    region = next((r for r in area.regions if r.type == 'WINDOW'), None)
    if not region or min(region.width, region.height) <= 1:
        return None
    return dict(window=window, area=area, region=region)


def prepare():
    if bpy.app.version != (5, 3, 1):
        raise ValueError('Blender 5.3.1 required')
    context = active_view()
    if not context:
        return False
    with bpy.context.temp_override(**context):
        ctx = bpy.context
        ctx.preferences.view.show_splash = False
        space = ctx.space_data
        for attr in ('show_region_toolbar', 'show_region_ui', 'show_region_header',
                     'show_region_tool_header', 'show_region_hud', 'show_gizmo'):
            if hasattr(space, attr):
                setattr(space, attr, False)
        space.overlay.show_text = False
        space.overlay.show_cursor = False
        space.overlay.show_extras = False
        space.overlay.show_relationship_lines = False
        if not ctx.screen.show_fullscreen:
            checked(bpy.ops.screen.screen_full_area(use_hide_panels=True))
            # Fullscreen replaces the screen, so resolve all RNA references again next tick.
            return False
        return (len(ctx.screen.areas) == 1 and
                ctx.region.width >= ctx.window.width - 2 and
                ctx.region.height >= ctx.window.height - 2)


def navigate(cmd):
    context = active_view()
    if not context or not context['window'].screen.show_fullscreen:
        raise ValueError('Viewport unavailable')
    with bpy.context.temp_override(**context):
        ctx = bpy.context
        view = ctx.region_data
        scene = ctx.scene
        op = cmd['op']
        if op == 'viewCamera':
            if view.view_perspective == 'CAMERA':
                view.view_perspective = 'PERSP'
            elif scene.camera:
                ctx.space_data.camera = scene.camera
                view.view_perspective = 'CAMERA'
            else:
                raise ValueError('Add a camera first')
        elif op == 'aspect':
            r = scene.render
            r.resolution_x, r.resolution_y = ((1920, 1080) if r.resolution_y > r.resolution_x
                                               else (1080, 1920))
            r.pixel_aspect_x = r.pixel_aspect_y = 1
            checked(bpy.ops.ed.undo_push(message='Camera aspect'))
        elif op == 'focus':
            if ctx.selected_objects:
                checked(bpy.ops.view3d.view_selected(use_all_regions=False))
            else:
                checked(bpy.ops.view3d.view_all(center=False))
        elif op == 'pick':
            x, y = number(cmd['x'], 1), number(cmd['y'], 1)
            if min(x, y) < 0 or ctx.mode != 'OBJECT':
                raise ValueError('Pick in object mode')
            xy = (x * ctx.region.width, (1-y) * ctx.region.height)
            origin = region_2d_to_origin_3d(ctx.region, view, xy)
            ray = region_2d_to_vector_3d(ctx.region, view, xy)
            hit, _, _, _, obj, _ = scene.ray_cast(ctx.evaluated_depsgraph_get(), origin, ray)
            checked(bpy.ops.object.select_all(action='DESELECT'))
            ctx.view_layer.objects.active = None
            if hit and obj and not obj.hide_select and obj.visible_get():
                obj.select_set(True)
                ctx.view_layer.objects.active = obj
        elif op == 'zoom':
            scale = number(cmd['scale'])
            if scale <= 0:
                raise ValueError('Invalid zoom')
            if view.view_perspective == 'CAMERA':
                view.view_camera_zoom = max(-30, min(600, view.view_camera_zoom+math.log(scale)*50))
            else:
                view.view_distance = max(.001, min(1e6, view.view_distance/scale))
        elif op in ('orbit', 'pan'):
            x, y = number(cmd['x']), number(cmd['y'])
            if view.view_perspective == 'CAMERA':
                view.view_perspective = 'PERSP'
            q = view.view_rotation
            if op == 'orbit':
                view.view_rotation = Quaternion((0, 0, 1), -.008*x) @ q @ Quaternion((1, 0, 0), -.008*y)
            else:
                view.view_location += q @ Vector((-x, y, 0)) * (.003*view.view_distance)
        else:
            raise ValueError('Unknown view operation')
        ctx.area.tag_redraw()
