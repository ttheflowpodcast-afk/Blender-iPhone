"""Studio Orbit. All Blender access stays on the host's main event loop."""
from pathlib import Path
from math import degrees, radians, isfinite, exp
from time import monotonic, strftime
from uuid import uuid4
import traceback
import bpy
from mathutils import Vector, Quaternion, Matrix
from bpy_extras.view3d_utils import (location_3d_to_region_2d, region_2d_to_origin_3d,
                                   region_2d_to_vector_3d)
from . import actions, motion


def destination(ext):
    root = Path.home()/'Documents'/'Studio'
    root.mkdir(parents=True, exist_ok=True)
    return root/(strftime('Orbit-%Y%m%d-%H%M%S-')+uuid4().hex[:8]+ext)


def new_camera(ctx):
    scene = ctx.scene
    if ctx.active_object:
        actions.execute(dict(op='camera', meters=2))
    else:
        bpy.ops.object.camera_add(location=(0,-4,0), rotation=(radians(90),0,0))
        scene.camera = ctx.object
    return scene.camera


def mark(label):
    actions.checked(bpy.ops.ed.undo_push(message='Studio • '+label))


def curves(obj):
    ad = obj.animation_data if obj else None
    if not ad or not ad.action or not ad.action_slot:
        return []
    return [curve for layer in ad.action.layers for strip in layer.strips
            for bag in strip.channelbags if bag.slot_handle == ad.action_slot.handle
            for curve in bag.fcurves]


class Workspace:
    def __init__(self):
        self.mode = 'scene'
        self.tool = 'move'
        self.axis = 0
        self.start = self.base = self.origin = self.preview = None
        self.rows = []
        self.recording = False
        self.initial = True
        self.play = None
        self.frame = 1
        self.marks = []
        self.dirty = True
        self.key_object = None

    def target(self, ctx):
        return ctx.scene.camera if self.mode == 'camera' else ctx.active_object

    def property(self, obj):
        return {'move':obj.location, 'rotate':obj.rotation_euler, 'scale':obj.scale}[self.tool]

    def set_value(self, obj, amount):
        if not isfinite(amount) or abs(amount)>100000:
            raise ValueError('Invalid value')
        if self.tool=='rotate' and obj.rotation_mode in ('QUATERNION','AXIS_ANGLE'):
            q=obj.matrix_basis.to_quaternion().to_euler()
            q[self.axis]=amount
            if obj.rotation_mode=='QUATERNION':
                obj.rotation_quaternion=q.to_quaternion()
            else:
                axis,angle=q.to_quaternion().to_axis_angle()
                obj.rotation_axis_angle=(angle,*axis)
        else:
            self.property(obj)[self.axis]=amount

    def read_value(self,obj):
        if self.tool=='rotate' and obj.rotation_mode in ('QUATERNION','AXIS_ANGLE'):
            return obj.matrix_basis.to_quaternion().to_euler()[self.axis]
        return self.property(obj)[self.axis]

    def snapshot(self, ctx):
        obj = self.target(ctx)
        s=ctx.scene
        r=s.render
        x,y=-1.,-1.
        label=''
        if obj and self.mode=='scene':
            p=location_3d_to_region_2d(ctx.region,ctx.region_data,obj.matrix_world.translation)
            if p is not None:
                x,y=p.x/max(1,ctx.region.width),p.y/max(1,ctx.region.height)
            value=self.read_value(obj)
            label=f'{degrees(value):.1f}°' if self.tool=='rotate' else f'{value:.3f}'
        elif s.camera:
            label=f'{s.camera.data.lens:.0f} mm   ·   {r.fps/r.fps_base:.2f} fps'
        if self.mode=='time':
            identity=(obj.session_uid if obj else None,s.frame_start,s.frame_end)
            if self.dirty or identity!=self.key_object:
                self.key_object=identity
                self.marks=sorted({round(pt.co.x) for c in curves(obj) for pt in c.keyframe_points
                                   if s.frame_start<=pt.co.x<=s.frame_end})
                self.dirty=False
        keys=self.marks[:128] if self.mode=='time' else []
        return [s.frame_current,s.frame_start,s.frame_end,r.fps/r.fps_base,x,y,
                int(bool(obj)),int(r.resolution_y>r.resolution_x),int(self.play is not None),
                len(keys),*keys],label

    def pose(self,ctx,packet):
        if self.base is None or not ctx.scene.camera:return
        m=Matrix([packet[1+i*4:5+i*4] for i in range(4)]).transposed().inverted()
        if self.origin is None:self.origin=m.copy()
        delta=self.origin.inverted() @ m
        delta.translation/=ctx.scene.unit_settings.scale_length
        self.preview=self.base @ delta
        ctx.scene.camera.matrix_world=self.preview
        if self.recording and len(self.rows)<3000:
            self.rows.append([packet[0],*m.translation,*m.to_quaternion()])

    def finish(self,ctx):
        sc=ctx.scene
        if self.base is not None and sc.camera:sc.camera.matrix_world=self.base
        base,self.base=self.base,None
        self.origin=None
        self.recording=False
        if len(self.rows)<2 or base is None:return
        keys=motion.resample(self.rows,self.take_start,sc.unit_settings.scale_length,
                             sc.render.fps,sc.render.fps_base)
        for row in keys:row[0]+=self.frame-1
        actions.execute(dict(op='take',keys=keys))
        self.rows=[]
        sc.frame_end=max(sc.frame_end,int(keys[-1][0]))
        ctx.space_data.camera=sc.camera
        sc.frame_set(self.frame)
        bpy.ops.object.select_all(action='DESELECT')
        sc.camera.select_set(True)
        ctx.view_layer.objects.active=sc.camera
        self.dirty=True
        return 'take'

    def animate(self,ctx):
        if self.play is None:return
        sc=ctx.scene
        f=self.frame+int((monotonic()-self.play)*sc.render.fps/sc.render.fps_base)
        f=sc.frame_start+(f-sc.frame_start)%(sc.frame_end-sc.frame_start+1)
        if sc.frame_current!=f:sc.frame_set(f)

    def command(self,ctx,line):
        op,_,tail=line.partition(' ')
        s=ctx.scene
        rv=ctx.region_data
        obj=self.target(ctx)
        if op not in ('change','commit','cancel','begin','number','play'):self.play=None
        if op in ('scene','camera','time'):
            if op=='camera':
                if not s.camera:new_camera(ctx)
                ctx.space_data.camera=s.camera
                rv.view_perspective='CAMERA'
                rv.view_camera_zoom=0
            elif op=='scene':rv.view_perspective='PERSP'
            elif self.mode=='camera' and s.camera:
                bpy.ops.object.select_all(action='DESELECT')
                s.camera.select_set(True)
                ctx.view_layer.objects.active=s.camera
            self.mode=op
            self.dirty=True
        elif op=='pick':
            x,y=map(float,tail.split())
            xy=(x*ctx.region.width,y*ctx.region.height)
            origin=region_2d_to_origin_3d(ctx.region,rv,xy)
            ray=region_2d_to_vector_3d(ctx.region,rv,xy)
            hit,_,_,_,target,_=s.ray_cast(ctx.evaluated_depsgraph_get(),origin,ray)
            bpy.ops.object.select_all(action='DESELECT')
            ctx.view_layer.objects.active=None
            if hit and target and not target.hide_select and target.visible_get():
                target.select_set(True)
                ctx.view_layer.objects.active=target
                return 'selected'
        elif op=='focus':
            if ctx.selected_objects:bpy.ops.view3d.view_selected(use_all_regions=False)
            else:bpy.ops.view3d.view_all(center=False)
        elif op in ('move','rotate','scale'):self.tool=op
        elif op in ('X','Y','Z'):self.axis='XYZ'.index(op)
        elif op in ('begin','number','change','commit','cancel') and obj:
            if op=='begin':self.start=self.read_value(obj)
            elif op=='number':
                v=actions.number(float(tail))
                self.set_value(obj,radians(v) if self.tool=='rotate' else v)
                mark('Value')
            elif self.start is not None:
                if op=='change':
                    v=float(tail)
                    self.set_value(obj,self.start+v*(radians(90) if self.tool=='rotate' else 1))
                else:
                    if op=='cancel':self.set_value(obj,self.start)
                    else:mark('Transform')
                    self.start=None
        elif op in ('pan','orbit','zoom'):
            camera=s.camera if self.mode=='camera' else None
            if op=='zoom':
                factor=max(.1,min(float(tail),10))
                if camera:camera.data.lens=max(8,min(300,camera.data.lens*factor))
                else:rv.view_distance=max(.001,min(1e6,rv.view_distance/factor))
                return
            dx,dy=map(float,tail.split())
            q=camera.matrix_world.to_quaternion() if camera else rv.view_rotation
            if op=='orbit':
                rot=Quaternion((0,0,1),-dx*.008) @ q @ Quaternion((1,0,0),-dy*.008)
                if camera:
                    m=rot.to_matrix().to_4x4()
                    m.translation=camera.matrix_world.translation
                    camera.matrix_world=m
                else:rv.view_rotation=rot
            else:
                d=q @ Vector((-dx,dy,0))*.003
                if camera:
                    m=camera.matrix_world.copy()
                    m.translation+=d
                    camera.matrix_world=m
                else:rv.view_location+=d*rv.view_distance
        elif op=='track':
            loc,q,_=s.camera.matrix_world.decompose()
            self.base=Matrix.LocRotScale(loc,q,None)
            self.origin=None
            self.rows=[]
        elif op=='record' and self.preview is not None:
            self.frame=s.frame_current
            self.take_start=self.preview.copy()
            self.rows=[]
            self.recording=True
        elif op=='finish':return self.finish(ctx)
        elif op=='aspect':
            r=s.render
            r.resolution_x,r.resolution_y=(1920,1080) if r.resolution_y>r.resolution_x else (1080,1920)
            r.resolution_percentage=100
            r.pixel_aspect_x=r.pixel_aspect_y=1
            mark('Aspect')
        elif op=='lens':
            s.camera.data.lens=float(tail)
            mark('Lens')
        elif op=='key' and obj:
            for prop in ('location','scale',{'QUATERNION':'rotation_quaternion','AXIS_ANGLE':'rotation_axis_angle'}.get(obj.rotation_mode,'rotation_euler')):
                obj.keyframe_insert(data_path=prop)
            if obj.type=='CAMERA':obj.data.keyframe_insert(data_path='lens')
            mark('Keyframe')
            self.dirty=True
            return 'key'
        elif op=='play':
            self.frame=s.frame_current
            self.play=monotonic() if self.play is None else None
        elif op in ('prev','next','frame'):
            f=int(tail) if tail else s.frame_current+(1 if op=='next' else -1)
            s.frame_set(max(s.frame_start,min(s.frame_end,f)))
        elif op=='newcam':new_camera(ctx)
        elif op=='light':bpy.ops.object.light_add(type='AREA', location=(0,0,3))
        elif op=='duplicate':bpy.ops.object.duplicate()
        elif op=='delete':bpy.ops.object.delete()
        elif op in ('undo','redo','hide','reveal','cube','sphere'):
            self.dirty=True
            if op in ('undo','redo'):
                actions.checked(getattr(bpy.ops.ed,op)())
            else:actions.execute(dict(op=op))
        elif op=='open':
            src=Path(tail)
            if src.suffix.lower()!='.blend' or not src.is_file():
                raise ValueError('Select a .blend file')
            with src.open('rb') as f:
                header=f.read(16)
            if len(header)<16 or not header.startswith((b'BLENDER',bytes.fromhex('28b52ffd'),bytes.fromhex('1f8b'))):
                raise ValueError('Invalid .blend file')
            if bpy.data.is_dirty:
                if bpy.data.version[:2]>bpy.app.version[:2]:
                    raise ValueError('Cannot back up a newer project')
                actions.save(destination('.blend'))
            actions.open_project(src)
            # A reload invalidates every RNA reference and all pending edits.
            self.__init__()
        elif op in ('share','save'):
            if bpy.data.version[:2]>bpy.app.version[:2]:raise ValueError('Newer project')
            dest=destination('.blend')
            actions.save(dest)
            return dest if op=='share' else 'saved'
        elif op=='render':
            if not s.camera:raise ValueError('Add a camera first')
            path=destination('.png')
            r=s.render
            width,height=r.resolution_x,r.resolution_y
            scale=min(1,1920/max(width,height))
            actions.preview(path,samples=8,size=(max(4,round(width*scale)),max(4,round(height*scale))))
            return path
