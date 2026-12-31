"""Use Blender's CLI to write a separate Kora example, then verify in a fresh process."""
import bpy
import os
import shutil
import sys
from pathlib import Path
from types import SimpleNamespace
from uuid import uuid4

assert bpy.app.version[:2]==(5,2)
sys.path.insert(0,str(Path.cwd()/'Madar'))
from Engine import documents
from Engine.derived import apply_map

if os.getenv('MADAR_WRITE_EXAMPLE'):
    assert Path(bpy.data.filepath).resolve()==Path('Madar/Resources/Kora.blend').resolve()
    example=Path(os.environ['MADAR_WRITE_EXAMPLE'])
    assert not example.exists()
    root=documents.root()
    (root/'Inbox').mkdir(parents=True,exist_ok=True)
    path=root/'Projects'/'example'/'Kora.blend'
    path.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(bpy.data.filepath,path)
    documents.open_copy('example/Kora.blend')
    active=bpy.context.active_object
    assert active.type=='MESH'
    name=str(uuid4())+'.png'
    shutil.copyfile(os.environ['MADAR_DEPTH'],root/'Inbox'/name)
    cmd=dict(kind='depth',model='DepthAnythingV2SmallF16',version='2.0',name=name,uid=active.session_uid,
             target=active.name,document='example/Kora.blend',mutation=0,frame=bpy.context.scene.frame_current,
             settings=dict(min=0,max=1,invert=False,method='CPU reference, FP32 accumulators'))
    apply_map(bpy.context,cmd,SimpleNamespace(path=path,mutation=0))
    (root/'Inbox'/name).unlink()
    saved=documents.save_copy(path,'Kora-Depth.blend')
    shutil.copyfile(saved,example)
    print('EXAMPLE_WRITTEN',example.stat().st_size)
else:
    active=bpy.context.active_object
    mat=active.active_material
    texture=next(n for n in mat.node_tree.nodes if n.type=='TEX_IMAGE' and n.image and 'Madar' in n.image)
    image=texture.image
    assert image.packed_file and image.colorspace_settings.name=='Non-Color'
    assert image.filepath.startswith('//') and not Path(bpy.path.abspath(image.filepath)).is_file()
    assert tuple(image.size)==(353,392)
    assert image.packed_file.data[24]==16
    assert texture.outputs['Color'].links[0].to_node.type=='DISPLACEMENT'
    pixels=image.pixels[::4]
    assert max(pixels)-min(pixels)>.2
    print('STANDALONE_KORA_COLD_PASS',active.name,tuple(image.size),image.colorspace_settings.name,
          'PNG16',image.packed_file.size)
