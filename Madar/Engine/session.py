from math import radians, degrees, isfinite, atan
from pathlib import Path
import bpy
from mathutils import Vector, Quaternion, Matrix
from bpy_extras.view3d_utils import (location_3d_to_region_2d, region_2d_to_origin_3d,
                                   region_2d_to_vector_3d)
from . import documents as io, edit, takes
from .gate import align_camera, camera_gate


def number(x, limit=100000):
    if type(x) not in (int, float) or not isfinite(x) or abs(x) > limit:
        raise ValueError("range")
    return x


def select(ctx, obj):
    for old in ctx.selected_objects:
        old.select_set(False)
    if obj is not None:
        obj.select_set(True)
    ctx.view_layer.objects.active = obj


def fullscreen(ctx):
    space = ctx.space_data
    # In 5.2 HEADER and TOOL_HEADER both update RGN_FLAG_HIDDEN. Reassigning an
    # already hidden overlapping region can restart its animated visibility toggle.
    # Change only visible regions, synchronously, before publishing a new scene.
    motion = ctx.preferences.view.use_reduce_motion
    try:
        ctx.preferences.view.use_reduce_motion = True
        for attr in ('show_region_tool_header','show_region_header','show_region_toolbar',
                     'show_region_asset_shelf','show_region_ui','show_region_hud','show_gizmo'):
            if getattr(space, attr, False):
                setattr(space, attr, False)
        if ctx.screen.show_fullscreen and any(r.type == 'TOOL_HEADER' and r.height>1
                                              for r in ctx.area.regions):
            space.show_region_header = False
    finally:
        ctx.preferences.view.use_reduce_motion = motion
    for attr in ('show_text','show_cursor','show_extras','show_relationship_lines'):
        setattr(space.overlay, attr, False)
    if not ctx.screen.show_fullscreen:
        io.finished(bpy.ops.screen.screen_full_area(use_hide_panels=True))


def frame_camera(ctx):
    target = ctx.active_object
    center = target.matrix_world.translation.copy() if target else Vector((0,0,0))
    data = bpy.data.cameras.new('Madar')
    camera = bpy.data.objects.new('Madar Camera', data)
    ctx.scene.collection.objects.link(camera)
    radius = max(.25, target.dimensions.length / 2 if target else 1)
    render = ctx.scene.render
    ratio = render.resolution_x / render.resolution_y
    distance = radius * 1.35 / __import__('math').sin(atan(.5*data.sensor_width*min(ratio,1/ratio)/data.lens))
    camera.location = center + Vector((.65,-1,.45)).normalized()*distance
    camera.rotation_euler = (center-camera.location).to_track_quat('-Z','Y').to_euler()
    ctx.scene.camera = ctx.space_data.camera = camera
    ctx.view_layer.update()
    align_camera(ctx)


class Session:
    def __init__(self):
        self.epoch = 0
        self.path = None
        self.initial = True
        self.dirty = False
        self.drag = None
        self.tracking = None
        self.pilot = None
        self.identity = None
        self.mutation = 0
        from .gateway import Gateway
        self.gateway = Gateway()

    def snapshot(self, ctx):
        scene, obj = ctx.scene, ctx.active_object
        render = scene.render
        info = dict(rev=self.epoch, dirty=self.dirty, frame=scene.frame_current,
                    first=scene.frame_start, last=scene.frame_end, fps=render.fps/render.fps_base,
                    camera=scene.camera.name if scene.camera else "",
                    lens=scene.camera.data.lens if scene.camera else 0,
                    width=render.resolution_x, height=render.resolution_y,
                    file=str(self.path.relative_to(io.root()/"Projects")) if self.path else "",
                    activeID=obj.session_uid if obj else -1, active=obj.name if obj else "", kind=obj.type if obj else "",
                    objects=[dict(name=x.name, kind=x.type, hidden=x.hide_get())
                             for x in list(ctx.view_layer.objects)[:512]])
        if obj:
            p=location_3d_to_region_2d(ctx.region,ctx.region_data,obj.matrix_world.translation)
            if p is not None:
                info['point']=[p.x/ctx.region.width,1-p.y/ctx.region.height]
            info['position']=list(obj.matrix_world.translation * scene.unit_settings.scale_length)
        rotation=ctx.region_data.view_rotation.inverted()
        info['axes']=[list(rotation @ Vector(v)) for v in ((1,0,0),(0,1,0),(0,0,1))]
        if scene.camera:
            info["cameraPosition"]=list(scene.camera.matrix_world.translation * scene.unit_settings.scale_length)
        info['gate']=camera_gate(ctx)
        info['mutation']=self.mutation
        info['renderer']=render.engine
        info['pixelAspect']=render.pixel_aspect_x/render.pixel_aspect_y
        info['missing']=sum(1 for img in bpy.data.images if img.source=='FILE' and not img.packed_file
           and img.filepath and img.filepath.startswith('//') and not Path(bpy.path.abspath(img.filepath)).is_file()) if not getattr(self,'missing_checked',False) else self.missing
        self.missing=info['missing']
        self.missing_checked=True
        edit.describe(ctx,info)
        return info

    def camera_control(self,ctx,cmd):
        scene=ctx.scene
        cam=scene.camera
        if self.drag or self.tracking or not cam or cam.type!='CAMERA':
            raise ValueError('camera')
        if cam.library or cam.constraints or cam.animation_data or cam.parent or cam.rigid_body:
            raise ValueError('lockedCamera')
        axis=cmd.get('axis')
        if axis not in ('right','up','forward','pan','tilt','roll'):
            raise ValueError('range')
        turn=axis in ('pan','tilt','roll')
        value=number(cmd['value'],360 if turn else 1000)
        key=(cmd['gesture'],cam.session_uid,scene.frame_current,axis)
        start=cam.matrix_world.copy()
        if self.pilot:
            if self.pilot[0]!=key:
                self.cancel_camera(ctx)
                raise ValueError('stale')
            start=self.pilot[1]
        if any(cam.lock_rotation if turn else cam.lock_location):
            raise ValueError('lockedCamera')
        if turn:
            local={'pan':'Y','tilt':'X','roll':'Z'}[axis]
            position,rotation,scale=start.decompose()
            delta=Quaternion(Vector((local=='X',local=='Y',local=='Z')),radians(-value if axis=='pan' else value))
            cam.matrix_world=Matrix.LocRotScale(position,rotation @ delta,scale)
        else:
            local={'right':(1,0,0),'up':(0,1,0),'forward':(0,0,-1)}[axis]
            shift=start.to_quaternion() @ Vector(local)
            cam.matrix_world=Matrix.Translation(shift * (value / scene.unit_settings.scale_length)) @ start
        self.pilot=(key,start)
        ctx.view_layer.update()
        if ctx.region_data and ctx.region_data.view_perspective!='CAMERA':
            align_camera(ctx)
        if cmd['op']=='cameraCommit':
            try:
                if value:
                    io.finished(bpy.ops.ed.undo_push(message='Madar camera'))
                    self.mutation+=1
                    self.dirty=True
            except Exception:
                self.cancel_camera(ctx)
                raise
            self.pilot=None
        return {}

    def cancel_camera(self,ctx):
        if self.pilot:
            key,start=self.pilot
            self.pilot=None
            camera=ctx.scene.camera
            if camera and camera.session_uid==key[1]:
                camera.matrix_world=start
                ctx.view_layer.update()

    def apply(self, ctx, cmd):
        op = cmd['op']
        if op == 'inspect':
            if 'mount' in cmd:
                io.bind(cmd['mount'],cmd['marker'])
            return {}
        if cmd.get('rev') != self.epoch:
            raise ValueError('stale')
        scene, obj, rv = ctx.scene, ctx.active_object, ctx.region_data
        if op in ('cameraSlide','cameraCommit'):
            return self.camera_control(ctx,cmd)
        if self.pilot and op!='inspect':
            self.cancel_camera(ctx)
        if op=='cameraCancel':
            return {}
        if self.tracking and op not in ('pose','stop'):
            raise ValueError("busy")
        if self.drag and op not in ('change','commit','cancel'):
            raise ValueError("busy")
        if op == 'pauseRemote':
            run=self.gateway.jobs.get(cmd.get('job'))
            if run and run.client==cmd.get('client') and run.status=='queued':run.set_state('paused')
            return {}
        if op == 'remoteFrame':
            return self.gateway.frame(ctx,self,cmd)
        if op in ('chatTools','chatReview','chatEdit'):
            from . import chat
            if op=='chatTools': return chat.catalog(ctx,cmd.get('share') is True)
            return chat.run(self,ctx,cmd)
        if op == 'gateway':
            return self.gateway.command(ctx,self,cmd)
        if op in ('open','new','close'):
            if self.dirty and not cmd.get("discard"):
                raise ValueError("unsaved")
            if op == 'open':
                self.path = io.open_copy(cmd['name'],cmd.get('size'))
            else:
                io.finished(bpy.ops.wm.read_homefile(use_factory_startup=True, load_ui=False))
                self.path = None
            self.missing_checked=False
            self.identity=io.identity(self.path)
            self.initial = True
            self.dirty = op == 'new'
            if self.dirty:
                # Publish a real, recoverable scene before returning the card.
                try:
                    self.path = io.save_copy(None)
                    self.identity = io.identity(self.path)
                finally:
                    self.dirty = False
            self.epoch += 1
            self.fresh=(self.epoch,self.mutation) if op=='new' else None
            return {}
        if op == 'save':
            self.path = io.save_copy(self.path,cmd.get("name"),expected=self.identity)
            self.identity=io.identity(self.path)
            self.mutation+=1
            self.path.with_name("."+self.path.name+".recovery.blend").unlink(missing_ok=True)
            self.dirty=False
            return {}
        if op=='export':
            from uuid import uuid4
            directory=io.root()/'Exports'
            directory.mkdir(parents=True,exist_ok=True)
            dest=directory/(uuid4().hex+'.zip')
            io.projects.export_tree(io.root()/'Projects'/self.path.relative_to(io.root()/'Projects').parts[0],dest)
            return dict(output=str(dest))
        if op=='saveRecovery':
            if self.dirty and self.path and not self.drag:
                io.save_copy(self.path,recovery=True)
            return {}
        if op=='view':
            kind=cmd['kind']
            if kind in ('SOLID','MATERIAL','WIREFRAME'):
                ctx.space_data.shading.type=kind
            elif kind=='CAMERA' and scene.camera:
                align_camera(ctx)
            else:
                rv.view_perspective='PERSP'
            return {}
        if op=='engines':
            from . import render
            return dict(engines=render.capabilities(scene),metalState=render.metal())
        if op in ('preview','png','cover','sequence'):
            from .render import image, intact
            from uuid import uuid4
            directory=io.root()/'Exports'
            directory.mkdir(parents=True,exist_ok=True)
            width=cmd.get('width',480)
            samples=cmd.get('samples',2)
            if op=='cover':
                dest=self.path.with_suffix('.madar.png')
            elif op=='preview':
                dest=directory/'preview.png'
            elif op=='sequence':
                import re
                if not re.fullmatch(r'[A-Fa-f0-9-]{1,40}',cmd['job']):
                    raise ValueError('invalid')
                directory=directory/cmd['job']
                directory.mkdir(exist_ok=True)
                frame=int(number(cmd['frame'],1048574))
                dest=directory/f'{frame:07}.png'
                expected_h=max(4,round(width*scene.render.resolution_y/scene.render.resolution_x/2)*2)
                if intact(dest,width,expected_h):
                    return dict(output=str(dest))
            else:
                dest=directory/(uuid4().hex+'.png')
            before=scene.frame_current
            try:
                if op=='sequence':
                    scene.frame_set(frame)
                from time import monotonic
                started=monotonic()
                engine=cmd.get('engine','CYCLES')
                device=cmd.get('device','CPU')
                image(scene,dest,width,samples,engine,device,
                      outline=cmd.get('outline',True),lighting=cmd.get('lighting','STUDIO'),
                      color=cmd.get('color','MATERIAL'))
                elapsed=monotonic()-started
            finally:
                if scene.frame_current!=before:
                    scene.frame_set(before)
            return dict(output=str(dest),renderSeconds=elapsed,usedEngine=engine,
                        requestedDevice=device if engine=='CYCLES' else 'ENGINE')
        if op=='stage':
            if not scene.camera:
                raise ValueError('camera')
            select(ctx,scene.camera)
            return {}
        if op=='track':
            self.tracking=takes.start(ctx)
            return {}
        if op in ('pose','stop'):
            if not self.tracking:
                raise ValueError("camera")
            takes.live(ctx,self.tracking,cmd)
            if op=='stop':
                self.tracking=None
            return {}
        if op == 'pick':
            x,y=number(cmd['x'],1),number(cmd['y'],1)
            xy=x*ctx.region.width,(1-y)*ctx.region.height
            if ctx.mode=='EDIT_MESH':
                io.finished(bpy.ops.view3d.select(location=(round(xy[0]),round(xy[1])),extend=cmd.get('extend',False)))
                return {}
            origin=region_2d_to_origin_3d(ctx.region,rv,xy)
            ray=region_2d_to_vector_3d(ctx.region,rv,xy)
            hit,_,_,_,target,_=scene.ray_cast(ctx.evaluated_depsgraph_get(),origin,ray)
            picked=target if hit and target.visible_get() and not target.hide_select else None
            if cmd.get("extend") and picked:
                picked.select_set(True)
                ctx.view_layer.objects.active=picked
            else:
                select(ctx,picked)
            return {}
        if op == 'select':
            select(ctx,ctx.view_layer.objects[cmd['name']] if cmd.get('name') else None)
            return {}
        if op in ('undo','redo'):
            io.finished(getattr(bpy.ops.ed,op)())
            self.dirty=True
            self.mutation+=1
            return {}
        if op=='frame':
            scene.frame_set(int(number(cmd['value'],1048574)))
            return {}
        if op in ('orbit','pan','zoom'):
            if op=='zoom':
                rv.view_distance=max(.005,min(1e5,rv.view_distance/max(.1,number(cmd['value']))))
            else:
                x,y=number(cmd['x']),number(cmd['y'])
                if op=='orbit':
                    rv.view_rotation=Quaternion((0,0,1),-x*.008) @ rv.view_rotation @ Quaternion((1,0,0),-y*.008)
                else:
                    rv.view_location+=rv.view_rotation @ Vector((-x,y,0))*.003*rv.view_distance
            ctx.area.tag_redraw()
            return {}
        if op=='focus':
            io.finished(bpy.ops.view3d.view_selected(use_all_regions=False))
            return {}
        if op in ('begin','transform'):
            if not obj or obj.library or ctx.mode!='OBJECT':
                raise ValueError("select")
            self.drag=(obj.name, obj.matrix_world.copy(), cmd['tool'], 'XYZ'.index(cmd['axis']),cmd.get('local',False))
            if op=='begin':
                return {}
        if op in ('change','transform','commit','cancel'):
            if not self.drag or not obj or obj.name!=self.drag[0]:
                raise ValueError("gesture")
            _,start,tool,axis,local=self.drag
            if op=='cancel':
                obj.matrix_world=start
                self.drag=None
                ctx.view_layer.update()
                return {}
            if op!='commit':
                try:
                    amount=number(cmd['value'])
                except (ValueError,KeyError):
                    self.drag=None
                    obj.matrix_world=start
                    ctx.view_layer.update()
                    raise
                direction=Vector((1,0,0) if axis==0 else (0,1,0) if axis==1 else (0,0,1))
                if local:
                    direction=start.to_quaternion() @ direction
                center=Matrix.Translation(start.translation)
                if tool=='move':
                    delta=Matrix.Translation(direction * (amount / scene.unit_settings.scale_length))
                elif tool=='rotate':
                    delta=Matrix.Rotation(radians(amount),4,direction)
                elif tool=='scale' and amount>0:
                    delta=Matrix.Scale(amount,4,direction)
                else:
                    obj.matrix_world=start
                    ctx.view_layer.update()
                    self.drag=None
                    raise ValueError("range")
                obj.matrix_world=center @ delta @ center.inverted() @ start
                ctx.view_layer.update()
                if op=='change':
                    return {}
            self.drag=None
        elif op=='take':
            select(ctx,takes.bake(ctx,cmd))
        elif op=='configureRender':
            from .render import settings
            for owner,attr,value in settings(scene,cmd['engine'],cmd['samples'],cmd['outline'],cmd['lighting'],cmd['color']):
                setattr(owner,attr,value)
        elif op in ('assistantAction','lightPreview'):
            from .derived import proposal
            result=proposal(ctx,cmd,self)
            if result is not None:
                return result
        elif op=='studioTexture':
            from .derived import texture
            texture(ctx,cmd,self)
        elif op=='dataMap':
            from .derived import apply_map
            apply_map(ctx,cmd,self)
        elif op=='camera':
            frame_camera(ctx)
        else:
            edit.edit(ctx,cmd)
        ctx.view_layer.update()
        if op=='aspect' and rv.view_perspective=='CAMERA':
            align_camera(ctx)
        io.finished(bpy.ops.ed.undo_push(message='Madar '+op))
        self.mutation+=1
        self.dirty=True
        return {}
