"""Bounded frame runs. The phone requests one step between UI events. No worker touches bpy."""
from uuid import uuid4
import json
from . import render,documents
from .actions import require

class FrameRun:
    def __init__(self,scene,client,target,args):
        first,last=args['first'],args['last']
        require(scene.camera and scene.frame_start<=first<=last<=scene.frame_end and last-first<120,'range')
        self.id=uuid4().hex
        self.client=client
        self.target=target
        self.frames=range(first,last+1)
        self.width=args['width']
        self.samples=args['samples']
        self.height=max(4,round(self.width*scene.render.resolution_y/scene.render.resolution_x/2)*2)
        require(self.width in (320,480,720,1080) and self.height<=1920,'range')
        self.folder=documents.root()/'Exports'/self.id
        self.folder.mkdir(parents=True,exist_ok=False)
        self.fps=scene.render.fps/scene.render.fps_base
        self.done=[]
        self.set_state('queued')

    def snapshot(self):
        return dict(job=self.id,status=self.status,firstFrame=self.frames.start,lastFrame=self.frames.stop-1,
            completed=list(self.done),total=len(self.frames),width=self.width,height=self.height,
            fps=self.fps,engine='CYCLES',device='CPU',samples=self.samples,cancellation='after current frame')

    def set_state(self,state):
        self.status=state
        temp=self.folder/'progress.tmp'
        temp.write_text(json.dumps(self.snapshot()))
        temp.replace(self.folder/'progress.json')

    def path(self,f):
        return self.folder/('%07d.png'%f)

    def resume(self):
        self.done=[f for f in self.done if self.path(f).is_file() and render.intact(self.path(f),self.width,self.height)]
        self.set_state('complete' if len(self.done)==len(self.frames) else 'queued')

    def step(self,scene):
        require(self.status=='queued','busy')
        f=next(v for v in self.frames if v not in self.done)
        original=scene.frame_current
        sub=scene.frame_subframe
        try:
            self.set_state('rendering')
            scene.frame_set(f)
            dest=self.path(f)
            if not dest.exists() or not render.intact(dest,self.width,self.height):
                render.image(scene,dest,self.width,self.samples,'CYCLES','CPU')
            self.done.append(f)
            self.done.sort()
            self.set_state('complete' if len(self.done)==len(self.frames) else 'queued')
        except Exception:
            self.set_state('failed')
            raise
        finally:
            scene.frame_set(original,subframe=sub)
        return self.snapshot()
