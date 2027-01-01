"""Public surface. No bpy imports, paths, generic operators, arbitrary node types or code."""
import hashlib
import json
import math
import re

MODERN = "2026-07-28"
LEGACY = "2025-11-25"
META = "io.modelcontextprotocol/"
INFO = {"name":"Madar","version":"2.0.4"}
CAPS = {"tools":{}, "resources":{}, "prompts":{}}
def digest(value):
    return hashlib.sha256(json.dumps(value, allow_nan=False, sort_keys=True,
                                     separators=(',',':')).encode()).hexdigest()

def integer(a,b): return dict(type='integer', minimum=a, maximum=b)
def number(a,b): return dict(type='number', minimum=a, maximum=b)
def choice(*values): return dict(type='string', enum=list(values))
def string(size,pattern): return dict(type='string', maxLength=size, minLength=1, pattern=pattern)
def shape(fields):
    return dict(type='object', properties=fields, required=list(fields), additionalProperties=False)

KEY=string(64,r'^[a-zA-Z0-9_-]{8,64}$')
REF=string(32,r'^[0-9a-f]{32}$')
TITLE=string(48,r'^[\w -]{1,48}$')
BOOL=dict(type='boolean')
UNIT=number(0,1)
FRAME=integer(1,1048574)
ENGINE=choice("CYCLES","BLENDER_EEVEE","BLENDER_WORKBENCH")
VECTOR={k:number(-1000,1000) for k in 'xyz'}
RGB={k:UNIT for k in 'rgb'}
ACTIONS=shape(dict(action=choice('warm','dolly','roughness'),amount=number(0,2000)))
PLAN=dict(type='array',items=ACTIONS,minItems=1,maxItems=3)

class Invalid(ValueError):
    pass

def validate(x,rule):
    t=rule['type']
    if t=='object':
        if type(x)!=dict or set(x)!=set(rule['properties']): raise Invalid('fields')
        for k,v in x.items(): validate(v,rule['properties'][k])
    elif t=='array':
        if type(x)!=list or not rule['minItems']<=len(x)<=rule['maxItems']: raise Invalid('count')
        for item in x: validate(item,rule['items'])
    elif t=='string':
        if type(x)!=str or ('enum' in rule and x not in rule['enum']): raise Invalid('enum')
        if 'pattern' in rule and (len(x)>rule['maxLength'] or not re.fullmatch(rule['pattern'],x)): raise Invalid('text')
    elif t=='boolean':
        if type(x)!=bool: raise Invalid('boolean')
    elif (('enum' in rule and x not in rule['enum']) or type(x) not in (int,float) or (t=='integer' and type(x)!=int)
          or not rule['minimum']<=x<=rule['maximum'] or not math.isfinite(x)):
        raise Invalid('range')

class MadarToolRegistry:
    def __init__(self):
        self.entries={}
    def add(self,key,scope,about,**fields):
        if scope!='read': fields=dict(target=REF,operationID=KEY,**fields)
        self.entries['madar_'+key]=(scope,dict(name='madar_'+key,
            description=about+('' if scope=='read' else ' Get target from madar_scene_get. Reuse operationID only for identical retries. Phone confirmation required.'),
            inputSchema=shape(fields),
            annotations=dict(readOnlyHint=scope=='read',destructiveHint=scope=='delete',
                             idempotentHint=True,openWorldHint=False)))
    def lookup(self,name,args):
        if not isinstance(name,str) or name not in self.entries: raise Invalid('name')
        scope,entry=self.entries[name]
        validate(args,entry['inputSchema'])
        return scope
    def page(self,cursor):
        parts=list(self.entries.values())
        indexes={str(i):i for i in range(0,len(parts),12)}
        if type(cursor)!=str or cursor not in indexes: raise Invalid('cursor')
        index=indexes[cursor]
        result=dict(tools=[e for _,e in parts[index:index+12]])
        if index+12<len(parts): result['nextCursor']=str(index+12)
        return result

REGISTRY=MadarToolRegistry()
add=REGISTRY.add
for name,doc in [('scene_get','Scene summary and opaque edit target.'),('capabilities','Registered render engines and limits.'),
                 ('scene_check','Resource warnings and estimated framing.'),('selection_get','Active selection IDs and types.'),
                 ('timeline_get','FPS, range and shot markers.')]:
    add(name,'read',doc)
add('objects_list','read','Page of at most 32 objects, starting at offset 0.',offset=integer(0,100000))
add('operation_status','read','Look up a write before retrying.',operationID=KEY)
add('preview','preview','Render 320px PNG via Cycles CPU, one sample. Shares a thumbnail.')
add('light_set','edit','Create warm light behind selection, energy in W (Sun in W/m²).',kind=choice('SUN','AREA','POINT','SPOT'),watts=integer(1,2000))
add('material_set','edit','Principled roughness, metallic and linear RGB on an independent material copy.',roughness=UNIT,metallic=UNIT,**RGB)
add('object_create','edit','Create and select a primitive in metres.',kind=choice('cube','sphere','plane','torus'))
add('object_select','edit','Select an object by session UID.',uid=integer(1,2**53-1))
add('transform','edit','World translation in metres, rotation in degrees or positive scale factor.',tool=choice('move','rotate','scale'),axis=choice('X','Y','Z'),value=number(-1000,1000))
add('duplicate','edit','Duplicate only the active object, optionally sharing geometry.',linked=BOOL)
add('delete','delete','Delete only the active local object.')
add('collection','edit','Link the active object to a new collection.',label=TITLE)
add('modifier','edit','Add a bounded modifier to a mesh.',kind=choice('BEVEL','ARRAY','MIRROR','SOLIDIFY','SUBSURF'),copies=integer(2,64))
add('mesh_edit','edit','Change the edit mode selection or mesh.',kind=choice('enter','exit','all','split','normals','unwrap'))
add('world','edit','Set background color in a copy of the world.',strength=number(0,10),**RGB)
add('camera_set','edit','Set lens (mm) and focus distance (m) or create a camera framing the selection.',create=BOOL,lens=number(8,300),focus=number(0,1000))
add('camera_path','edit','Dolly towards the subject without overwriting camera keys.',seconds=number(.1,30))
add('timeline_set','edit','Set range and integer frame rate.',first=FRAME,last=FRAME,fps=integer(1,120))
add('shot_markers','edit','Add shot markers at distinct unoccupied frames.',frames=dict(type='array',minItems=1,maxItems=32,items=FRAME))
add('keyframes','edit','Insert transform keys at the current frame.')
add('animation_curves','edit','Change interpolation on the active object at the current frame.',kind=choice('LINEAR','BEZIER','CONSTANT'))
add('shape_key','edit','Key an existing non-basis shape by index.',index=integer(1,1024),value=UNIT)
add('bone_pose','edit','Key a local pose bone by index with an XYZ Euler rotation in degrees.',index=integer(0,4095),**{k:number(-180,180) for k in 'xyz'})
add('render_configure','edit','Apply a registered render engine and sample count.',engine=ENGINE,samples=integer(1,64))
add('project_save_copy','save','Save a new .blend alongside this project. Never overwrite.',title=TITLE)
add('project_export','export','Build a local ZIP. No project bytes are sent.')
add('plan_preview','preview','Review 1–3 unique actions. Warm W, dolly seconds, roughness %. Two CPU preview frames.',
    steps=PLAN)
add('plan_apply','edit','Commit an approved, unchanged plan once.',plan=REF)
add('undo','edit','Undo last Blender operation.')
add('redo','edit','Redo last Blender operation.')
add('casablanca_layout','edit','Build a 30 second proxy animation on a fresh factory scene only.')
add('frame_set','edit','Seek to an existing frame.',frame=FRAME)
add('render_start','render','Queue up to 120 local frames, Cycles CPU. Width 320/480/720/1080 px. No image sharing.',
    first=FRAME,last=FRAME,width=dict(type='integer',minimum=320,maximum=1080,enum=[320,480,720,1080]),samples=integer(1,16))
add('job_status','read','Read the progress of your own render only. Completed frame numbers, not files.',job=REF)
add('job_cancel','render','Pause only your own job after the current frame. Keep completed frames.',job=REF)
add('job_resume','render','Recheck your completed PNGs and resume missing frames in the same scene.',job=REF)
SHA=string(64,r'^[0-9a-f]{64}$')
PREVIEW=string(80,r'^madar://preview/[a-fA-F0-9-]{32,36}$')
PASS=dict(template=choice('pass'),graph=SHA,asset=PREVIEW)
add('models_list','read','Supported local model formats. Does not download or activate anything.')
add('ai_suggest','read','Suggest a bounded review template without loading a model.',goal=choice('warm','dolly','warm_dolly','tile'))
add('comfy_capabilities','read','MCP exposes only the offline, no-model studio subset. Server selection stays on the phone.')
add('comfy_workflows','read','Reviewed local workflows and graph fingerprints.')
add('comfy_validate','read','Check a local template fingerprint and a recent preview reference.',**PASS)
add('comfy_submit','studio','Save an approved preview via local LoadImage → SaveImage. No network, no generation charge.',**PASS)
add('comfy_status','read','Status of a local studio job for this client and scene.',job=REF)
add('comfy_cancel','studio','Cancel only a pending local studio job. Completed assets remain unchanged.',job=REF)
add('comfy_results','read','Local result reference and checksum. Does not send the image.',job=REF)
add('comfy_apply','edit','Apply only an approved studio image as sRGB base color on a material copy.',job=REF,asset=REF)
