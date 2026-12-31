"""MCP compatibility for the embedded Python runtime. Only the local transport sets client/ticket."""
from uuid import uuid4
from time import monotonic
from itertools import islice
import json
import bpy
from .registry import REGISTRY, META, MODERN, LEGACY, CAPS, INFO, Invalid, digest
from . import actions,render
from .actions import require
from . import documents as io

PROMPTS={f'{name}-{lang}':text for name,ar,en in [
    ('lighting','اقترح ضوءاً دافئاً خلف التحديد واعرض معاينة.','Review a warm rim light behind the selection.'),
    ('motion','اقترح تقريب الكاميرا لثلاث ثوانٍ دون استبدال مفاتيح.','Review a three second dolly without replacing keys.'),
    ('audit','افحص الكاميرا والإضاءة والخامات.','Check the camera, lighting and missing materials.')
    ] for lang,text in [('ar',ar),('en',en)]}
RESOURCES={'madar://scene':'scene_get','madar://selection':'selection_get','madar://timeline':'timeline_get'}

def entity(obj):
    return dict(uid=obj.session_uid,name=obj.name[:120],kind=obj.type)

def read(ctx,sess,key,a,target):
    s,o=ctx.scene,ctx.active_object
    if key=='scene_get':
        return dict(target=target,revision=sess.epoch,mutation=sess.mutation,frame=s.frame_current,
            first=s.frame_start,last=s.frame_end,fps=s.render.fps/s.render.fps_base,
            active=entity(o) if o else None,camera=entity(s.camera) if s.camera else None,
            count=len(ctx.view_layer.objects),dirty=sess.dirty)
    if key=='capabilities':
        return dict(blender=bpy.app.version_string,engines=render.capabilities(s),metalProbe=render.metal(),
                    preview='Cycles CPU, 320 px, one sample',maxBytes=1048576,autoexec=False,
                    unavailable=['arbitrary scripts','remote downloads','unrestricted file access'])
    if key=='objects_list':
        start=a['offset']
        rows=[entity(x) for x in islice(ctx.view_layer.objects,start,start+33)]
        return dict(objects=rows[:32],nextOffset=start+32 if len(rows)>32 else None)
    if key=='selection_get':
        return dict(active=entity(o) if o else None,selection=[entity(x) for x in ctx.selected_objects[:64]],
                    selectedCount=len(ctx.selected_objects),mode=ctx.mode,roughness=getattr(getattr(o,'active_material',None),'roughness',None))
    if key=='timeline_get':
        return dict(first=s.frame_start,last=s.frame_end,current=s.frame_current,fps=s.render.fps/s.render.fps_base,
                    markers=[dict(frame=m.frame,label=m.name) for m in islice(s.timeline_markers,64)])
    if key=='scene_check':
        from bpy_extras.object_utils import world_to_camera_view
        outside=[]; missing=[]
        for obj in islice(ctx.view_layer.objects,512):
            if obj.type!='MESH': continue
            if not obj.active_material: missing.append(obj.session_uid)
            if s.camera:
                x,y,z=world_to_camera_view(s,s.camera,obj.matrix_world.translation)
                if z<=0 or not (0<=x<=1 and 0<=y<=1): outside.append(obj.session_uid)
        return dict(camera=bool(s.camera),lights=sum(o.type=='LIGHT' for o in s.objects),
            noMaterial=missing[:32],outsideOriginEstimate=outside[:32],inspected=min(512,len(s.objects)),
            missingRelativeImages=getattr(sess,'missing',0))
    raise Invalid('unsupported')

def tool(data,failed=False):
    return dict(isError=failed,structuredContent=data,
                content=[dict(type='text',text=json.dumps(data,ensure_ascii=False,allow_nan=False))])

class Gateway:
    def __init__(self):
        self.nonce=uuid4().hex
        self.clients={}
        self.plans={}
        self.writes={}
        self.tickets={}
        self.previews={}
        self.jobs={}
        from .studio import Studio
        self.studio=Studio()

    def frame(self,ctx,sess,c):
        run=self.jobs.get(c.get('job'))
        require(run and run.client==c.get('client') and self.target(ctx,sess)==run.target,'stale')
        data=run.step(ctx.scene)
        return dict(rpc=json.dumps(data))
    def target(self,ctx,sess):
        return digest([self.nonce,str(sess.path),sess.epoch,sess.mutation,ctx.scene.frame_current,
            ctx.mode,ctx.active_object.session_uid if ctx.active_object else -1,
            ctx.scene.camera.session_uid if ctx.scene.camera else -1,
            sorted(x.session_uid for x in ctx.selected_objects)])[:32]

    def command(self,ctx,sess,c):
        now=monotonic()
        for records in (self.plans,self.tickets,self.previews):
            for k,v in list(records.items()):
                if v[0]<=now:
                    del records[k]
                    if records is self.previews:
                        try: (io.root()/'Exports'/'Review'/v[-1]).unlink(missing_ok=True)
                        except OSError: pass
        client=c['client']
        if c.get('revoke'):
            self.clients.pop(client,None)
            self.studio.revoke(client)
            for k in list(self.writes):
                if k[0]==client:del self.writes[k]
            for jid,run in list(self.jobs.items()):
                if run.client==client:
                    self.jobs.pop(jid)
                    if run.status=='queued': run.set_state('paused')
            for store in (self.tickets,self.plans):
                for k,v in list(store.items()):
                    if v[1]==client: del store[k]
            return dict(rpc='{}')
        msg=c['message']
        method=msg.get('method')
        p=msg.get('params',{})
        rid=msg.get('id')
        reply=dict(jsonrpc='2.0',id=rid)
        def response(value=None,error=None,**extra):
            if error: reply['error']=error
            elif value is not None:
                if modern: value.update(resultType='complete',_meta={META+'serverInfo':INFO})
                reply['result']=value
            return dict(rpc=json.dumps(reply,ensure_ascii=False,allow_nan=False),**extra)
        def fault(code,text,**data):
            return response(error=dict(code=code,message=text,data=data))
        modern=False
        if (msg.get('jsonrpc')!='2.0' or type(method)!=str or type(p)!=dict or
                ('id' in msg and type(rid) not in (str,int)) or len(str(rid))>96):
            return fault(-32600,'Invalid Request')
        meta=p.get('_meta',{})
        if type(meta)!=dict: return fault(-32602,'Invalid metadata')
        version=meta.get(META+'protocolVersion')
        if version is not None:
            if version!=MODERN: return fault(-32022,'Unsupported protocol version',supported=[MODERN,LEGACY],requested=version)
            if type(meta.get(META+'clientCapabilities'))!=dict: return fault(-32602,'Missing client capabilities')
            modern=True
        if not modern and method=='initialize':
            if type(p.get('clientInfo'))!=dict or type(p.get('capabilities'))!=dict: return fault(-32602,'Initialize')
            self.clients[client]='pending'
            return response(dict(protocolVersion=LEGACY,capabilities=CAPS,serverInfo=INFO))
        if rid is None:
            if not modern and method=='notifications/initialized' and self.clients.get(client)=='pending':
                self.clients[client]='ready'
            return dict(rpc='')
        if method=='ping': return response({})
        if not modern and self.clients.get(client)!='ready': return fault(-32600,'Initialize this client first')
        if modern and method=='server/discover':
            return response(dict(supportedVersions=[MODERN,LEGACY],capabilities=CAPS,ttlMs=60000,cacheScope='private'))
        try:
            if method=='tools/list': return response(REGISTRY.page(p.get('cursor','0')))
            if method in ('resources/list','prompts/list') and 'cursor' in p: raise Invalid('cursor')
            if method=='prompts/list': return response(dict(prompts=[dict(name=k,description=v) for k,v in PROMPTS.items()]))
            if method=='prompts/get':
                return response(dict(messages=[dict(role='user',content=dict(type='text',text=PROMPTS[p['name']]))]))
            target=self.target(ctx,sess)
            if method=='resources/list':
                items=[dict(uri=k,name=v,mimeType='application/json') for k,v in RESOURCES.items()]
                for handle,(_,owner,mark,file) in self.previews.items():
                    if owner==client and mark==target: items.append(dict(uri=handle,name='Preview',mimeType='image/png'))
                return response(dict(resources=items))
            if method=='resources/read':
                uri=p.get('uri')
                if uri in self.previews:
                    _,owner,mark,file=self.previews[uri]
                    require(owner==client and mark==target,'stale')
                    # Only the SHA-bound client who consented to this transfer can reread it.
                    return response(dict(contents=[dict(uri=uri,mimeType='image/png')]),reviewFiles=[file])
                if uri not in RESOURCES: return fault(-32002,'Unknown resource')
                value=read(ctx,sess,RESOURCES[uri],{},target)
                return response(dict(contents=[dict(uri=uri,mimeType='application/json',text=json.dumps(value))]))
            if method!='tools/call': return fault(-32601,'Method not found')
            name=p['name']; args=p.get('arguments',{})
            scope=REGISTRY.lookup(name,args)
            key=name[6:]
            opid=(client,sess.epoch,args.get('operationID'))
            if key.startswith('job_'):
                job=self.jobs.get(args['job'])
                require(job and job.client==client and job.target==target,'stale')
                if key=='job_status':return response(tool(job.snapshot()))
            if key=='operation_status':
                record=self.writes.get(opid)
                return response(tool(dict(state=record[1] if record else 'unknown')))
            if scope=='read':
                if key.startswith('comfy_') or key in ('models_list','ai_suggest'):
                    return response(tool(self.studio.execute(key,args,client,target,self.previews,sess,ctx)))
                return response(tool(read(ctx,sess,key,args,target)))
            require(sess.path and not sess.drag and not sess.tracking,'busy')
            fingerprint=digest([client,name,args])
            if opid in self.writes:
                h,state,saved=self.writes[opid]
                require(h==fingerprint,'conflict')
                require(state=='complete','uncertain')
                return response(tool(saved))
            require(args['target']==target,'stale')
            review=dict(tool=name,arguments=args)
            if key.startswith('comfy_'):
                self.studio.check(key,args,client,target,self.previews)
                review['location']='Local only. No upload. No charge.'
            if key=='plan_apply':
                _,owner,stamp,steps=self.plans.get(args['plan'],(0,None,None,None))
                require(owner==client and stamp==target,'stale')
                review['actions']=steps
            if key=='render_start':
                require(0<=args['last']-args['first']<120,'range')
                review['cost']=dict(engine='Cycles CPU',frames=args['last']-args['first']+1,samples=args['samples'])
            if key=='job_resume':review['cost']=job.snapshot()
            if key=='plan_preview': actions.plan_data(ctx,args['steps'])
            if not c.get('ticket'):
                require(len(self.tickets)<12 and len(self.writes)<1024,'limit')
                ticket=uuid4().hex
                self.tickets[ticket]=(now+60,client,fingerprint,target)
                return dict(review=json.dumps(review,ensure_ascii=False),ticket=ticket,scope=scope)
            item=self.tickets.pop(c['ticket'],None)
            require(item and item[1:]==(client,fingerprint,target),'stale')
            self.writes[opid]=(fingerprint,'uncertain',None)
            files=[]; data={}
            if key.startswith('comfy_'):
                data=self.studio.execute(key,args,client,target,self.previews,sess,ctx)
            elif key=='render_start':
                from .jobs import FrameRun
                require(len(self.jobs)<16,'limit')
                run=FrameRun(ctx.scene,client,target,args)
                self.jobs[run.id]=run
                data=run.snapshot()
            elif key in ('job_cancel','job_resume'):
                if key=='job_resume':job.resume()
                elif job.status!='complete':job.set_state('paused')
                data=job.snapshot()
            elif key=='preview': files=[actions.preview(ctx.scene)]
            elif key=='plan_preview':
                require(len(self.plans)<8,'limit')
                data,files=actions.plan(ctx,args['steps'],True)
                ref=uuid4().hex
                self.plans[ref]=(monotonic()+180,client,target,args['steps'])
                data['plan']=ref
            elif key=='plan_apply':
                self.plans.pop(args['plan'])
                actions.checkpoint(sess)
                data,_=actions.plan(ctx,steps,False)
                actions.commit(sess,ctx,'plan')
            elif key=='project_save_copy':
                require(args['title'].strip(),'invalid')
                io.save_copy(sess.path,args['title']+'.blend')
                data['saved']=True
            elif key=='project_export':
                sess.apply(ctx,dict(op='export',rev=sess.epoch))
                data['localZip']=True
            else: actions.apply(sess,ctx,key,args)
            data.update(read(ctx,sess,'scene_get',{},self.target(ctx,sess)))
            if files:
                data['previews']=[]
                for file in files:
                    uri='madar://preview/'+file[:-4]
                    self.previews[uri]=(monotonic()+180,client,target,file)
                    data['previews'].append(uri)
            self.writes[opid]=(fingerprint,'complete',data)
            return response(tool(data),reviewFiles=files)
        except (KeyError,TypeError,Invalid):
            return fault(-32602,'Invalid parameters')
        except (ValueError,OSError,RuntimeError,ReferenceError,AttributeError) as exc:
            from .runtime import public_error
            reason=public_error(exc)
            if str(exc)=='uncertain': reason='uncertain'
            return response(tool(dict(reason=reason,retryable=reason=='busy'),True))
