"""Trusted templates. Edit links use the Comfy workflow 0.4 convention. Only API graphs execute."""
import json,sys
from pathlib import Path
model='v1-5-pruned-emaonly-fp16.safetensors'
prompt='Moroccan zellige ceramic tiles, cobalt blue eight pointed stars on white, interlocking geometric mosaic, flat orthographic seamless surface, intricate symmetrical, no lettering'
def api(name):
    graph={}
    def node(index,kind,**args):
        graph[str(index)]=dict(class_type=kind,inputs=args)
        return [str(index),0]
    if name not in ('text','zellige'): image=node(1,'LoadImage',image='input.png')
    if name in ('pass','resize','sequence','upscale'):
        if name in ('resize','sequence'):
            image=node(2,'ImageScale',image=image,upscale_method='lanczos',width=512,height=0,crop='disabled')
        if name=='upscale':
            modelref=node(2,'UpscaleModelLoader',model_name='RealESRGAN_x2plus.pth')
            image=node(3,'ImageUpscaleWithModel',upscale_model=modelref,image=image)
    else:
        ckpt=node(4,'CheckpointLoaderSimple',ckpt_name=model)
        pos=node(5,'CLIPTextEncode',text=prompt if name=='zellige' else 'Atlantic coast at sunset, Casablanca, Morocco',clip=['4',1])
        neg=node(6,'CLIPTextEncode',text='watermark, letters, text, people',clip=['4',1])
        vae=['4',2]
        if name in ('text','zellige'):
            latent=node(7,'EmptyLatentImage',width=512,height=512,batch_size=1)
        elif name in ('inpaint','outpaint'):
            if name=='outpaint':
                image=node(2,'ImagePadForOutpaint',image=image,left=64,top=64,right=64,bottom=64,feathering=16)
                mask=['2',1]
            else: mask=node(2,'LoadImageMask',image='mask.png',channel='red')
            latent=node(7,'VAEEncodeForInpaint',pixels=image,vae=vae,mask=mask,grow_mask_by=6)
        else:
            latent=node(7,'VAEEncode',pixels=image,vae=vae)
            if name=='control':
                depth=node(2,'LoadImage',image='depth.png')
                cn=node(3,'ControlNetLoader',control_net_name='control_v11f1p_sd15_depth.pth')
                pos=node(11,'ControlNetApplyAdvanced',positive=pos,negative=neg,control_net=cn,image=depth,strength=.7,start_percent=0.,end_percent=.9)
                neg=['11',1]
        latent=node(8,'KSampler',model=ckpt,seed=20251231,steps=18,cfg=6.5,sampler_name='euler',scheduler='normal',
                    positive=pos,negative=neg,latent_image=latent,denoise=.45 if name in ('img','control') else 1.)
        result=node(9,'VAEDecode',samples=latent,vae=vae)
        if name in ('inpaint','outpaint'):
            result=node(12,'ImageCompositeMasked',destination=image,source=result,x=0,y=0,resize_source=False,mask=mask)
        image=result
    node(10,'SaveImage',images=image,filename_prefix='Madar')
    return graph

def template(name,info):
    g=api(name)
    editor=dict(last_node_id=max(map(int,g)),last_link_id=0,nodes=[],links=[],groups=[],config={},extra={"madarTemplate":name},version=.4)
    nodes={};fields={};models=[];ports={}
    for i,(idx,record) in enumerate(g.items()):
        k=record['class_type']
        outputs=info[k]['output'] if k in info else {'UpscaleModelLoader':['UPSCALE_MODEL'],'ImageUpscaleWithModel':['IMAGE']}[k]
        if k=='SaveImage':outputs=[]
        n=dict(id=int(idx),type=k,pos=[40+320*(i//3),40+360*(i%3)],size=[300,320],flags={},order=i,mode=0,
               inputs=[],outputs=[dict(name=v,type=v,links=[],slot_index=j) for j,v in enumerate(outputs)],
               properties={'Node name for S&R':k},widgets_values=[])
        nodes[idx]=n
        editor['nodes'].append(n)
    for idx,record in g.items():
        n=nodes[idx]
        for param,value in record['inputs'].items():
            if isinstance(value,list):
                src,slot=value; link=len(editor['links'])+1
                port=nodes[src]['outputs'][slot]
                port['links'].append(link)
                editor['links'].append([link,int(src),slot,int(idx),len(n['inputs']),port['type']])
                n['inputs'].append(dict(name=param,type=port['type'],link=link))
                ports[idx+'.'+param]=port['type']
            else:
                fields[idx+'.'+param]=len(n['widgets_values'])
                n['widgets_values'].append(value)
                if param=='seed':n['widgets_values'].append('fixed')
                if param=='image':n['widgets_values'].append('image')
                if param in ('ckpt_name','control_net_name','model_name'):models.append(value)
    editor['last_link_id']=len(editor['links'])
    return dict(id=name,version=1,api=g,editor=editor,fields=fields,ports=ports,models=models,outputs=['10'],
                nodes=sorted({n['class_type'] for n in g.values()}))
if __name__=='__main__':
    catalog=json.load(open(sys.argv[1]))
    rows=[template(k,catalog) for k in ['pass','resize','text','zellige','img','control','inpaint','outpaint','sequence','upscale']]
    Path('Madar/Resources/Workflows.json').write_text(json.dumps(rows,ensure_ascii=False,indent=2)+'\n')
    out=Path('Madar/Workflows')
    out.mkdir(exist_ok=True)
    for t in rows:
        for fmt in ['api','editor']:
            (out/(t['id']+'.'+fmt+'.json')).write_text(json.dumps(t[fmt],indent=2)+'\n')
