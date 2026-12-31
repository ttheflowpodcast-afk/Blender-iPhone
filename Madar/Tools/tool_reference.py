"""Export only the registered tools, validate all examples and reject undeclared fields."""
import sys,json
from pathlib import Path
sys.path.insert(0,str(Path('Madar').absolute()))
from Engine.registry import REGISTRY,Invalid
values={'target':'0'*32,'job':'1'*32,'asset':'2'*32,'plan':'3'*32,'graph':'4'*64,'operationID':'example_202',
        'title':'Review202','label':'Shot 1','kind':'AREA','offset':0,'first':1,'last':12,'fps':24,
        'seconds':3,'steps':[dict(action='warm',amount=350),dict(action='dolly',amount=3)],
        'roughness':.42,'metallic':0,'r':.05,'g':.2,'b':.65,'value':1,'width':320,'lens':50,'focus':4,
        'strength':1,'samples':1,'watts':350,'frames':[1,97],'copies':4}
tested=set('scene_get object_create timeline_get preview operation_status light_set plan_preview plan_apply undo redo project_save_copy casablanca_layout frame_set render_start job_status job_cancel job_resume comfy_capabilities comfy_workflows comfy_submit comfy_validate comfy_status comfy_cancel comfy_results comfy_apply'.split())
docs=[];schemas=[]
for name,(scope,d) in REGISTRY.entries.items():
    key=name[6:]
    schema=d['inputSchema']
    args={}
    for k,v in schema['properties'].items():
        if 'enum' in v:args[k]=v['enum'][0]
        elif k=='asset' and key in ['comfy_validate','comfy_submit']:args[k]='madar://preview/'+'2'*32
        elif k in values:args[k]=values[k]
        elif v['type']=='boolean':args[k]=False
        else:args[k]=max(0,v['minimum'])
    REGISTRY.lookup(name,args)
    try: REGISTRY.lookup(name,{**args,'op':'inspect'})
    except Invalid:pass
    else:raise AssertionError(name)
    if key.startswith('comfy_'):module='studio'
    elif key.startswith('job_') or key=='render_start':module='jobs'
    elif scope in ('read','save','export') or key in ['plan_apply','plan_preview']:module='gateway'
    else:module='actions'
    status='MCP fixture' if key in tested else 'schema'
    undo='Blender' if scope in ('edit','delete') and key not in ['undo','redo','object_select','frame_set','mesh_edit'] else '—'
    schemas.append(dict(scope=scope,definition=d,example=dict(name=name,arguments=args)))
    example=json.dumps(args,ensure_ascii=False,separators=(',',':'))
    docs.append(f'| {name} | {scope} | {module}.py | {undo} | {status} | {d["description"].split(" Get target")[0]} | '+chr(96)+example+chr(96)+' |')
Path('docs/Madar-202-tools.json').write_text(json.dumps(schemas,indent=2,ensure_ascii=False)+'\n')
Path('docs/Madar-202-tools.md').write_text('''# Madar 202 tool map

The JSON companion contains the exact input schemas, enums, ranges, annotations and examples. Run python3 Madar/Tools/tool_reference.py to regenerate both files from Engine/registry.py. Each row goes through gateway.py in the Blender timer. Read structuredContent and check isError before using any result. Parameter and method errors are JSON-RPC errors. A write normally includes a fresh scene summary and target. Renders and Studio jobs include their own job and status. No job identifier is a path.

Use the new target from madar_scene_get on every independent edit. Replace sentinel IDs and hashes with live values from prior replies. Replace uid with a current object UID. Generate a new operationID once per intent and retain it on a retry of exactly the same request. Check madar_operation_status after transport ambiguity. A different client or project must never retry the prior operation. A preview URI comes from previews, a graph digest from comfy_workflows, a plan ID from plan_preview and a local asset ID from comfy_results.

The MCP fixture column identifies a subset exercised by Tests/MCP/client.py, loss.py or casablanca.py in addition to schema validation. A schema result alone covers example shape and extra-key rejection. Blender undo applies to the edit, never to files or transfers. The actual operator and mode determine the available stack. The desk and device verification report lists the narrower device scope.

| Tool | Permission | Handler | Undo | Test | Operation | Example arguments |
|---|---|---|---|---|---|---|
'''+'\n'.join(docs)+'\n')
print('SCHEMA_EXAMPLES_STRICT_PASS',len(schemas))
