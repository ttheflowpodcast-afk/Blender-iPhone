"""On-device ChatGPT tool. Only the native editor can submit a reviewed batch."""
import json
from uuid import uuid4
from . import actions, documents as io
from .registry import REGISTRY, BOOL, TITLE, choice, integer, number, shape, validate, Invalid

# Reuse the same closed schemas as MCP. Model input never contains a target,
# a ticket, a file path, a script or an operator name to invoke dynamically.
TOOLS = {}
for key in (
    'object_create object_select transform duplicate delete collection modifier mesh_edit '
    'light_set material_set world camera_set camera_path timeline_set shot_markers '
    'keyframes animation_curves shape_key bone_pose render_configure frame_set '
    'undo redo project_save_copy project_export'
).split():
    entry = REGISTRY.entries['madar_' + key][1]
    params = entry['inputSchema']['properties']
    TOOLS[key] = (entry['description'].split(' Get target')[0],
                  {k:v for k,v in params.items() if k not in ('operationID','target')})

WIDTH = dict(type='integer', minimum=320, maximum=1080, enum=[320,480,720,1080])
TOOLS.update({
    'mp4': ('Render a silent local H.264 clip of 1 to 120 frames. Requires explicit approval.',
            dict(width=WIDTH, samples=integer(1,16), first=integer(1,1048574), last=integer(1,1048574))),
    'mesh_form': ('In edit mode, modify selected geometry. Distance in Blender units. Segments only affect bevel.',
                  dict(kind=choice('extrude','inset','bevel'),value=number(-10,10),segments=integer(1,16))),
    'primitive': ('Create and select an additional mesh primitive.',
                  dict(kind=choice('cylinder','cone','circle','icosphere','grid','monkey'))),
    'smooth': ('Smooth or flat shading on the active mesh only.',dict(enabled=BOOL)),
    'light_color': ('Linear RGB on the active light.',dict(r=number(0,1),g=number(0,1),b=number(0,1))),
    'lens': ('Change only the active camera focal length in mm.',dict(value=number(8,300))),
    'roughness': ('Set only roughness on a private copy of the active material.',dict(value=number(0,1))),
    'camera_move': ('Local metres or degrees. Negative moves in reverse.',
                    dict(axis=choice('forward','right','up','pan','tilt','roll'),value=number(-360,360))),
    'camera_select': ('Select the active scene camera.', {}),
    'aspect': ('True for 9:16, false for 16:9.',dict(portrait=BOOL)),
    'exposure': ('Exposure in stops.',dict(value=number(-10,10))),
    'light_add': ('Create and select a light at Z=3.',dict(kind=choice('SUN','AREA','POINT','SPOT'))),
    'light_power': ('Power of selected light.',dict(value=number(0,100000))),
    'rename': ('Rename the selected object.',dict(label=TITLE)),
    'view': ('Viewport display mode.',dict(kind=choice('SOLID','MATERIAL','WIREFRAME','CAMERA','PERSP'))),
    'focus': ('Frame selection in the viewport.',{}),
    'png': ('Local Cycles PNG, width in pixels.',dict(width=WIDTH,samples=integer(1,16))),
    'panel': ('Open a Madar editor panel.',dict(kind=choice('model','materials','camera','timeline','export'))),
})
ALONE = {'delete','undo','redo','project_export','project_save_copy','png','mp4'}
NAV = {'object_select','camera_select','view','panel','focus','frame_set'}

def catalog(ctx,share):
    schemas = [dict(shape(dict(action=choice(k), **fields)),description=about)
               for k,(about,fields) in TOOLS.items()]
    params = shape(dict(summary=dict(type='string'),
                        actions=dict(type='array',minItems=0,maxItems=12,items=dict(anyOf=schemas))))
    data = dict(parameters=params)
    if share:
        data['objects'] = [dict(uid=o.session_uid,name=o.name,kind=o.type)
                           for o in list(ctx.view_layer.objects)[:64] if o.visible_get()]
    return dict(rpc=json.dumps(data,ensure_ascii=False))

def check(session,ctx,cmd):
    obj = ctx.active_object
    actions.require(session.path and cmd.get('document') == str(session.path.relative_to(io.root()/'Projects'))
        and cmd.get('mutation') == session.mutation and cmd.get('frame') == ctx.scene.frame_current
        and cmd.get('uid') == (obj.session_uid if obj else -1)
        and cmd.get('target') == (obj.name if obj else ''),'stale')
    steps = cmd.get('actions')
    actions.require(type(steps)==list and 1<=len(steps)<=12,'invalid')
    for i,item in enumerate(steps):
        key = item.get('action') if type(item)==dict else None
        actions.require(type(key)==str and key in TOOLS,'unsupported')
        try:
            validate(item,shape(dict(action=choice(key),**TOOLS[key][1])))
        except Invalid:
            raise ValueError('invalid') from None
        if key in ALONE: actions.require(len(steps)==1,'invalid')
        if key=='panel': actions.require(i==len(steps)-1,'invalid')
        if key=='mp4':
            actions.require(ctx.scene.frame_start<=item['first']<=item['last']<=ctx.scene.frame_end
                            and item['last']-item['first']<120,'range')
            actions.require(ctx.scene.camera,'camera')
        if key=='mesh_form' and item['kind']!='extrude': actions.require(item['value']>=0,'range')
        if key=='delete': actions.require(obj and obj.select_get() and obj!=ctx.scene.camera,'select')
        if key=='transform' and item['tool']=='scale': actions.require(item['value']>0,'range')
        if key=='timeline_set': actions.require(item['first']<=item['last'],'range')
    return steps

def run(session,ctx,cmd):
    from .runtime import public_error
    steps = check(session,ctx,cmd)
    if cmd['op']=='chatReview': return {}
    # The Swift video writer handles MP4 after chatReview, never via chatEdit.
    actions.require(steps[0]['action']!='mp4','unsupported')
    receipt = dict(done=0)
    result = {}
    if any(s['action'] not in NAV | {'png','project_export','project_save_copy'} for s in steps):
        receipt['backup'] = actions.checkpoint(session).name
    def local(op,**args):
        return session.apply(ctx,dict(op=op,rev=session.epoch,**args))
    for item in steps:
        a = item.copy()
        key = a.pop('action')
        try:
            if ctx.mode!='OBJECT' and key not in ('mesh_edit','mesh_form','undo','redo','view','focus','panel'):
                raise ValueError('mode')
            if key=='primitive':
                import bpy
                actions.require(ctx.mode=='OBJECT','mode')
                ops=bpy.ops.mesh
                io.finished({'cylinder':ops.primitive_cylinder_add,'cone':ops.primitive_cone_add,
                    'circle':ops.primitive_circle_add,'icosphere':ops.primitive_ico_sphere_add,
                    'grid':ops.primitive_grid_add,'monkey':ops.primitive_monkey_add}[a['kind']]())
                actions.commit(session,ctx,key)
            elif key in ('mesh_form','smooth'):
                obj=actions.editable(ctx.active_object)
                actions.require(obj.type=='MESH' and obj.data.users==1 and not obj.data.library,'mesh')
                if key=='mesh_form':
                    actions.require(ctx.mode=='EDIT_MESH' and len(ctx.selected_objects)==1,'mode')
                    actions.require(len(obj.data.vertices)<50000,'limit')
                    local('mesh',**a)
                else:
                    actions.require(ctx.mode=='OBJECT','mode')
                    for poly in obj.data.polygons: poly.use_smooth=a['enabled']
                    obj.data.update()
                    actions.commit(session,ctx,key)
            elif key=='lens':
                cam=actions.editable(ctx.scene.camera)
                actions.require(cam.data.users==1 and not cam.data.library and not cam.data.animation_data,'camera')
                local('lens',**a)
            elif key=='roughness':
                obj=actions.editable(ctx.active_object)
                mat,node=actions.copy_material(obj)
                try:
                    actions.require(not node.inputs['Roughness'].is_linked,'linked')
                    node.inputs['Roughness'].default_value=mat.roughness=a['value']
                    actions.assign(obj,mat)
                finally:
                    if not mat.users:
                        import bpy
                        bpy.data.materials.remove(mat)
                actions.commit(session,ctx,key)
            elif key=='camera_move': local('cameraCommit',gesture=uuid4().hex,**a)
            elif key=='camera_select': local('stage')
            elif key=='light_add': local('add',**a)
            elif key in ('light_power','light_color'):
                o=actions.editable(ctx.active_object)
                actions.require(o.type=='LIGHT' and o.data.users==1 and not o.data.library,'linked')
                if key=='light_power': local('light',**a)
                else:
                    o.data.color=actions.color(a)
                    actions.commit(session,ctx,key)
            elif key=='rename':
                o=actions.editable(ctx.active_object)
                actions.require(a['label'].strip() and len(a['label'].encode())<=63,'invalid')
                o.name=a['label']
                actions.commit(session,ctx,key)
            elif key=='project_save_copy':
                receipt['saved']=io.save_copy(session.path,a['title']+'.blend').name
            elif key=='project_export': result=local('export')
            elif key=='panel': receipt['panel']=a['kind']
            elif key in ('aspect','exposure','view','focus','png'):
                if key=='view' and a['kind']=='CAMERA': actions.require(ctx.scene.camera,'camera')
                result=local(key,**a)
            else: actions.apply(session,ctx,key,a)
            receipt['done']+=1
        except Exception as exc:
            receipt['failure']=public_error(exc)
            break
    return dict(result,rpc=json.dumps(receipt,ensure_ascii=False))
