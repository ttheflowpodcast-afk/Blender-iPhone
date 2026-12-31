"""Reviewed local graph only. No server selection, URL, prompts or executable JSON from a peer."""
from hashlib import sha256
from time import monotonic
from uuid import uuid4
from pathlib import Path
import json,struct
from . import documents as io, actions, derived, render
from .actions import require
from .registry import digest

GRAPH={'1':{'class_type':'LoadImage','inputs':{'image':'input.png'}},
       '10':{'class_type':'SaveImage','inputs':{'images':['1',0],'filename_prefix':'Madar'}}}
TEMPLATE=dict(template='pass',version=1,graph=digest(GRAPH),cost=0,location='device')
def file_id(session):
    return str(session.path.relative_to(io.root()/'Projects'))

def read(key,a):
    if key=='comfy_capabilities':
        return dict(local=['LoadImage','SaveImage'],externalSubmission=False,manualServerSelection=True)
    if key=='comfy_workflows':
        return dict(workflows=[TEMPLATE])
    if key=='models_list':
        return dict(supported=['FastViTT8F16','FastViTT8F16Headless','DepthAnythingV2SmallF16','DeepLabV3FP16',
            'Qwen3-0.6B-Q8_0.gguf','openai_whisper-tiny','MadarX2.mlpackage'],installed='check on phone',remoteInstall=False)
    if key=='ai_suggest':
        if a['goal']=='tile':return dict(template='zellige',execution='Review in Studio on phone',upload=False)
        return dict(steps=[dict(action=k,amount=350 if k=='warm' else 3) for k in a['goal'].split('_')],automatic=False)

def png(path):
    require(not path.is_symlink() and path.is_file() and path.stat().st_size<=(3<<20),'outside')
    with path.open('rb') as file: header=file.read(24)
    width,height=struct.unpack('>II',header[16:24])
    require(width==320 and 1<=height<=1920 and render.intact(path,width,height),'invalidMap')
    return path.read_bytes()

class Studio:
    def __init__(self):
        self.jobs={}

    def revoke(self,client):
        self.jobs={k:v for k,v in self.jobs.items() if v['client']!=client}

    def check(self,key,a,client,target,previews):
        if key in ('comfy_validate','comfy_submit'):
            require(a['graph']==TEMPLATE['graph'],'stale')
            expires,owner,mark,name=previews.get(a['asset'],(0,None,None,None))
            require(expires>monotonic() and client==owner and mark==target,'stale')
            return name
        run=self.jobs.get(a['job'])
        require(run and run['client']==client and run['target']==target,'stale')
        if key in ('comfy_apply','comfy_results'):
            require(run['state']=='complete','busy')
        if key=='comfy_apply':require(a['asset']==run['asset'],'stale')
        return run

    def execute(self,key,a,client,target,previews,session,ctx):
        result=read(key,a)
        if result is not None:return result
        item=self.check(key,a,client,target,previews)
        if key=='comfy_validate':return dict(valid=True,**TEMPLATE)
        if key=='comfy_submit':
            require(len(self.jobs)<32,'limit')
            base=io.root()/'Exports'/'Review'
            require(not base.is_symlink() and not base.parent.is_symlink(),'outside')
            data=png(base/item)
            job=uuid4().hex
            item=dict(client=client,target=target,job=job,state='queued',name=item,
                      checksum=sha256(data).hexdigest(),asset=uuid4().hex,frame=ctx.scene.frame_current,
                      expires=monotonic()+60,ready=monotonic()+1)
            self.jobs[job]=item
        elif key=='comfy_cancel':
            require(item['state']=='queued','conflict')
            item['state']='cancelled'
        elif key=='comfy_apply':
            data=png(item['output'])
            require(sha256(data).hexdigest()==item['checksum'],'stale')
            folder=io.root()/'Inbox'
            folder.mkdir(exist_ok=True)
            require(not folder.is_symlink(),'outside')
            temp=folder/(str(uuid4())+'.png')
            with temp.open('xb') as f:f.write(data)
            try:
                o=ctx.active_object
                require(o,'select')
                derived.texture(ctx,dict(name=temp.name,uid=o.session_uid,target=o.name,document=file_id(session),
                    mutation=session.mutation,frame=ctx.scene.frame_current,role='color'),session)
                actions.commit(session,ctx,'studio')
            finally:temp.unlink(missing_ok=True)
        d=dict(job=item['job'],status=item['state'],**TEMPLATE)
        if key=='comfy_results':d.update(asset=item['asset'],sha256=item['checksum'],frame=item['frame'])
        return d

    def pump(self,session,ctx,current):
        now=monotonic()
        for item in self.jobs.values():
            if item['state']!='queued' or item['ready']>now:continue
            if now>=item['expires'] or item['target']!=current(ctx,session):
                item['state']='stale'
                continue
            try:
                base=io.root()/'Exports'/'Review'
                require(not base.is_symlink() and not base.parent.is_symlink(),'outside')
                data=png(base/item['name'])
                require(sha256(data).hexdigest()==item['checksum'],'stale')
                gallery=io.root()/'Studio'/sha256(file_id(session).encode()).hexdigest()
                require(not gallery.parent.is_symlink() and not gallery.is_symlink(),'outside')
                gallery.mkdir(exist_ok=True,parents=True)
                output=gallery/(item['asset']+'.png')
                with output.open('xb') as f:f.write(data)
                with output.with_suffix('.png.json').open('x') as f:
                    json.dump(dict(frame=item['frame'],job=item['job'],**TEMPLATE),f)
                item.update(output=output,state='complete')
            except (ValueError,OSError,struct.error):
                item['state']='failed'
            break
