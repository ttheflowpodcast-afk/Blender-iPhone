"""Fixed command vocabulary. UI supplies names relative to the app workspace."""
import json,uuid,os
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import bpy
import _phone_studio as bridge
from . import projects,actions,motion

POOL=ThreadPoolExecutor(max_workers=1)
pending=None
revision=0
ready=False
view_error=None

def workspace():
    return Path(os.environ['HOME'])/'Library'/'Application Support'/'PhoneStudio'

def inside(folder,name):
    root=workspace()/folder
    p=(root/projects.validate_name(name)).resolve(strict=True)
    if not p.is_relative_to(root.resolve()):
        raise ValueError('Outside library')
    return p

def run(cmd):
    global revision,ready
    root=workspace()
    library=root/'Projects'
    library.mkdir(parents=True,exist_ok=True)
    op=cmd['op']
    if op=='ready':
        if view_error:
            raise ValueError(view_error)
        return dict(ready=ready, engine=bpy.app.version_string)
    if op=='list':
        entries=sorted((p for p in library.rglob('*') if p.suffix.lower()=='.blend'
                        and not p.relative_to(library).parts[0].startswith('.')),
                       key=lambda p:p.stat().st_mtime,reverse=True)
        return {'projects':[str(p.relative_to(library)) for p in entries[:512]]}
    if op=='inspect':
        return actions.scene_info()
    if cmd.get('rev')!=revision:
        raise ValueError('Refresh scene')
    if op in ('pan','zoom','orbit','pick','focus','viewCamera','aspect'):
        from . import viewport
        viewport.navigate(cmd)
        return {'active':bpy.context.active_object.name if bpy.context.active_object else ''}
    if op=='open':
        p=inside('Projects',cmd['name'])
        if p.suffix.lower()!='.blend':
            raise ValueError('Select a blend')
        actions.open_project(p)
        ready=False
        revision+=1
        return {}  # Blender replaces window and scene references until the next event tick.
    elif op=='new':
        actions.checked(bpy.ops.wm.read_homefile(use_factory_startup=True))
        ready=False
        revision+=1
        return {}  # Blender replaces window and scene references until the next event tick.
    elif op=='save':
        if bpy.data.version[:2]>bpy.app.version[:2]:
            raise ValueError('Newer Blender project. Save disabled to avoid data loss')
        active=Path(bpy.data.filepath).resolve() if bpy.data.filepath else None
        if active and active.is_relative_to(library.resolve()):
            dest=active.parent
        else:
            dest=library/uuid.uuid4().hex
            dest.mkdir()
        path=dest/('Studio-'+uuid.uuid4().hex[:8]+'.blend')
        actions.save(path)
        return {'file':str(path.relative_to(root))}
    elif op=='preview':
        path=root/(uuid.uuid4().hex+'.png')
        actions.preview(path,size=None)
        return {'file':path.name}
    elif op=='capture':
        scene=bpy.context.scene
        if not scene.camera:
            raise ValueError('No scene camera')
        keys=motion.resample(cmd['rows'],scene.camera.matrix_world,scene.unit_settings.scale_length,
            scene.render.fps,scene.render.fps_base,cmd.get('gain',1),.045,cmd.get('ground',False))
        path=root/(uuid.uuid4().hex+'.json')
        path.write_text(json.dumps(cmd['rows']))
        return actions.execute(dict(op='take',keys=keys))
    else:
        return actions.execute(cmd)
    return actions.scene_info()

def transfer(token,cmd):
    root=workspace()
    if cmd['op']=='import':
        src=inside('Inbox',cmd['name'])
        try:
            entries=projects.intake(src,root/'Projects',lambda:bridge.cancelled(token))
            return {'projects':[str(p.relative_to(root/'Projects')) for p in entries]}
        finally:
            src.unlink(missing_ok=True)
    path=inside('Projects',cmd['name'])
    folder=path.relative_to(root/'Projects').parts[0]
    out=root/(uuid.uuid4().hex+'.zip')
    projects.export_tree(root/'Projects'/folder,out)
    return {'file':out.name}

def tick():
    global pending,ready,view_error
    if not ready and not bpy.app.background:
        try:
            from . import viewport
            ready=viewport.prepare()
            view_error=None
        except Exception as exc:
            view_error=str(exc)[:160]
    token=None
    try:
        if pending:
            token,job=pending
            if not job.done():
                return .05
            pending=None
            result=job.result()
        else:
            item=bridge.receive()
            if not item:
                return 1/60
            token,raw=item
            if bridge.cancelled(token):
                raise InterruptedError()
            cmd=json.loads(raw)
            if cmd['op'] in ('import','export'):
                pending=(token,POOL.submit(transfer,token,cmd))
                return .05
            result=run(cmd)
        bridge.complete(token,json.dumps(dict(result,rev=revision),ensure_ascii=False))
    except Exception as exc:
        if token:
            message=str(exc) if isinstance(exc,ValueError) else type(exc).__name__
            bridge.complete(token,json.dumps(dict(error=message,rev=revision)))
    return 1/60

def register():
    bpy.utils.register_class(actions.STUDIO_OT_translate)
    bpy.app.timers.register(tick,persistent=True)

def unregister():
    if bpy.app.timers.is_registered(tick):
        bpy.app.timers.unregister(tick)
    bpy.utils.unregister_class(actions.STUDIO_OT_translate)
    POOL.shutdown(wait=False,cancel_futures=True)
