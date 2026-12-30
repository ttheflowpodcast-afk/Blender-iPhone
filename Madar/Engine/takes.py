from mathutils import Matrix, Quaternion, Vector
from .motion import resample

def start(ctx):
    camera=ctx.scene.camera
    if not camera:
        raise ValueError("camera")
    if camera.constraints or camera.animation_data:
        raise ValueError("fixed")
    loc,rot,_=camera.matrix_world.decompose()
    return camera.name,camera.matrix_world.copy(),Matrix.LocRotScale(loc,rot,None)

def live(ctx,state,c):
    name,original,base=state
    camera=ctx.scene.objects[name]
    if c["op"]=='stop':
        camera.matrix_world=original
        return
    a,b=c['rows']
    q=Quaternion(a[4:]).normalized().inverted()
    shift=(q @ (Vector(b[1:4])-Vector(a[1:4])))*float(c['gain'])/ctx.scene.unit_settings.scale_length
    camera.matrix_world=base @ Matrix.LocRotScale(shift,q @ Quaternion(b[4:]).normalized(),None)
    ctx.view_layer.update()

def bake(ctx,c):
    scene=ctx.scene
    src=scene.camera
    if not src:
        raise ValueError('camera')
    rows=resample(c['rows'],src.matrix_world,scene.unit_settings.scale_length,
                  scene.render.fps,scene.render.fps_base,c.get('gain',1),c.get('smooth',0))
    take=src.copy()
    take.data=src.data.copy()
    take.animation_data_clear()
    take.data.animation_data_clear()
    take.parent=None
    take.constraints.clear()
    take.scale=(1,1,1)
    take.name='Madar Take'
    take.rotation_mode='QUATERNION'
    scene.collection.objects.link(take)
    first=scene.frame_current
    for frame,x,y,z,w,i,j,k in rows:
        take.location=(x,y,z)
        take.rotation_quaternion=(w,i,j,k)
        for path in ('location','rotation_quaternion'):
            take.keyframe_insert(data_path=path,frame=first+frame-1)
    if take.animation_data and take.animation_data.action:
        take.animation_data.action.name=take.name
    scene.camera=ctx.space_data.camera=take
    scene.frame_end=max(scene.frame_end,first+len(rows)-1)
    scene.frame_set(first)
    return take
