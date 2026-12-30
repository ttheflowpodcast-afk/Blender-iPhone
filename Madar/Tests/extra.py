import bpy

def more(call):
    yield from call('begin',tool='rotate',axis='Y')
    yield from call('change',value=25)
    yield from call('cancel')
    assert abs(bpy.context.active_object.rotation_euler.y)<1e-5
    yield from call('edit')
    yield from call('mesh',kind='all')
    yield from call('mesh',kind='bevel',value=.05,segments=2)
    import bmesh
    mesh=lambda:bmesh.from_edit_mesh(bpy.context.active_object.data)
    assert len(mesh().verts)>8
    yield from call('undo')
    assert len(mesh().verts)==8
    yield from call('redo')
    assert len(mesh().verts)>8
    yield from call('edit')
    assert len(bpy.context.active_object.data.vertices)>8
    yield from call('modifier',kind='SUBSURF')
    undone=yield from call('undo')
    assert not undone['mods']
    yield from call('redo')
    yield from call('material',kind='Metallic',value=.65)
    clay=yield from call('undo')
    assert clay['metal']<.01
    metal=yield from call('redo')
    assert abs(metal['metal']-.65)<.001
    yield from call('node',kind='ShaderNodeTexNoise')
    nodes=yield from call('node',kind='ShaderNodeValToRGB')
    node={n['kind']:n['name'] for n in nodes['nodes']}
    for a,b in [('ShaderNodeTexNoise','ShaderNodeValToRGB'),('ShaderNodeValToRGB','ShaderNodeBsdfPrincipled')]:
        yield from call('connect',source=node[a],target=node[b],input=0,output=0)
    old=yield from call('undo')
    assert len(old['links'])==2
    connected=yield from call('redo')
    assert len(connected['links'])==3
    print('MATERIAL_UNDO_PASS',flush=True)
    yield from call('key')
    yield from call('frame',value=30)
    yield from call('transform',axis='Y',tool='move',value=.1)
    yield from call('key')
    result=yield from call('shiftKey',value=36)
    assert result['tracks'][0]['frames']==[24,36],result['tracks']
    yield from call('interpolation',kind='LINEAR')
    yield from call('frame',value=1)
    rows=[[i/60,i/600,0,0,1,0,0,0] for i in range(601)]
    yield from call('track')
    yield from call('pose',rows=[rows[0],rows[-1]],gain=1)
    yield from call('stop')
    take=yield from call('take',rows=rows)
    assert any(len(t['frames'])==241 for t in take['tracks'])
    portrait=yield from call('aspect',portrait=True)
    assert portrait['height']==1920
    gate=portrait['gate']
    assert min(gate)>=-.01 and max(gate)<=1.01,gate
    print('CAMERA_GATE_PASS',gate,flush=True)
    yield from call('preview',width=320,samples=1)
    yield from call('aspect',portrait=False)
    yield from call('save',name='Edited.blend')
    for f in range(1,4):
        yield from call('sequence',frame=f,width=320,samples=1,job='1234')
    assert bpy.context.scene.frame_current==1
    from madar.documents import root
    png=root()/'Exports/1234/0000001.png'
    original=png.stat().st_mtime_ns
    yield from call('sequence',frame=1,width=320,samples=1,job='1234')
    assert png.stat().st_mtime_ns==original
    data=bytearray(png.read_bytes())
    data[len(data)//2]^=1
    png.write_bytes(data)
    yield from call('sequence',frame=1,width=320,samples=1,job='1234')
    from madar.render import intact
    assert intact(png,320,180) and png.read_bytes()!=data
    print('CHECKPOINT_PASS',flush=True)
    yield from call('open',name='أرشيف تجريبي/Edited.blend')
    cube=bpy.data.objects['مكعب']
    assert cube.modifiers[0].type=='SUBSURF'
    assert len(cube.data.vertices)>8
    assert len(cube.active_material.node_tree.links)==3
    assert abs(cube.active_material.metallic-.65)<.001
    assert bpy.context.scene.camera.name.startswith('Madar Take')
    yield from call('new')
    yield from call('transform',tool='move',axis='X',value=100001,error='range')
    yield from call('save',name='Fresh.blend')
    print('EDIT_MOTION_RENDER_PASS',flush=True)
    from pathlib import Path
    from madar.documents import root
    library=root()/'Projects'
    saved=yield from call('inspect')
    fresh=library/saved['file']
    yield from call('transform',axis='X',tool='move',local=True,value=.2)
    yield from call('saveRecovery')
    assert fresh.with_name('.Fresh.blend.recovery.blend').is_file()
    yield from call('save')
    assert fresh.with_name('.Fresh.blend.previous.blend').is_file()
    assert not fresh.with_name('.Fresh.blend.recovery.blend').exists()
    yield from call('pick',x=.5,y=.5)
    yield from call('transform',axis='Z',tool='move',value=.25)
    fresh.touch()
    yield from call('save',error='conflict')
    yield from call('save',name='Version.blend')
    assert not list(fresh.parent.glob('.write-*'))
    for leaf,data,error in [('New.blend',b'BLENDER17-01v0503','newer'),('Broken.blend',b'broken','invalid')]:
        (fresh.parent/leaf).write_bytes(data)
        yield from call('open',name=str((fresh.parent/leaf).relative_to(library)),error=error)
    yield from call('open',name='أرشيف تجريبي/Edited.blend')
    yield from call('stage')
    yield from call('transform',axis='X',local=True,tool='move',value=.1)
    yield from call('undo')
    yield from call('close',discard=True)
    import shutil
    shutil.copy2(library/'أرشيف تجريبي/Input.blend',fresh.parent/'Missing.blend')
    partial=yield from call('open',name=str((fresh.parent/'Missing.blend').relative_to(library)))
    assert partial['missing']>=1
    yield from call('close')
    print('RECOVERY_CONFLICT_PASS',flush=True)
