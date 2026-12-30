"""Project the true camera bounds into the active Metal viewport."""
from math import sqrt
from bpy_extras.view3d_utils import location_3d_to_region_2d


def align_camera(ctx):
    scene,rv=ctx.scene,ctx.region_data
    camera=scene.camera
    if not camera or camera.type!='CAMERA':
        return
    ctx.space_data.camera=camera
    rv.view_perspective='CAMERA'
    r=scene.render
    ratio=r.resolution_x*r.pixel_aspect_x/(r.resolution_y*r.pixel_aspect_y)
    w,h=ctx.region.width,ctx.region.height
    span=min(.94*w,.68*h*ratio)*max(1,1/ratio)/max(w,h,1)
    rv.view_camera_zoom=max(-30,min(600,(sqrt(span*4)-sqrt(2))*50))
    rv.view_camera_offset=(0,0)
    rv.update()


def camera_gate(ctx):
    camera=ctx.scene.camera
    if ctx.region_data.view_perspective!='CAMERA' or not camera or camera.type!='CAMERA':
        return None
    ctx.region_data.update()
    corners=camera.data.view_frame(scene=ctx.scene)
    projected=[location_3d_to_region_2d(ctx.region,ctx.region_data,camera.matrix_world.normalized() @ v)
               for v in corners]
    if any(p is None for p in projected):
        return None
    x=[p.x/ctx.region.width for p in projected]
    y=[1-p.y/ctx.region.height for p in projected]
    return [min(x),min(y),max(x),max(y)]
