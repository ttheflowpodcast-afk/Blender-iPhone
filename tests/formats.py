"""Exercise desktop import and export independently with a factory mesh."""
import bpy,tempfile,os,json
from pathlib import Path
formats=[
    ('obj','wm.obj_export','wm.obj_import',{}),
    ('ply','wm.ply_export','wm.ply_import',{}),
    ('stl','wm.stl_export','wm.stl_import',{}),
    ('glb','export_scene.gltf','import_scene.gltf',{'export_format':'GLB'}),
    ('gltf','export_scene.gltf','import_scene.gltf',{'export_format':'GLTF_SEPARATE'}),
    ('fbx','export_scene.fbx','wm.fbx_import',{}),
    ('usd','wm.usd_export','wm.usd_import',{}),
    ('usdz','wm.usd_export','wm.usd_import',{}),
    ('abc','wm.alembic_export','wm.alembic_import',{'start':1,'end':1,'as_background_job':False})]
def op(name):
    ns,cmd=name.split('.')
    return getattr(getattr(bpy.ops,ns),cmd)

def attempt(folder,ext,writer,reader,flags):
    bpy.ops.wm.read_factory_settings(use_empty=False)
    dest=folder/('sample.'+ext)
    result={}
    try:
        assert 'FINISHED' in op(writer)(filepath=str(dest),**flags)
        assert dest.is_file() and dest.stat().st_size
        result['export']=True
        bpy.ops.wm.read_factory_settings(use_empty=True)
        assert 'FINISHED' in op(reader)(filepath=str(dest),**({'as_background_job':False} if ext=='abc' else {}))
        assert any(obj.type=='MESH' and len(obj.data.vertices)>0 for obj in bpy.context.scene.objects)
        result['import']=True
    except Exception as e:
        result['failure']=type(e).__name__
    return result
with tempfile.TemporaryDirectory() as tmp:
    results={f[0]:attempt(Path(tmp),*f) for f in formats}
print('FORMAT_TEST',json.dumps(results))
if os.environ.get('FORMAT_OUTPUT'):
    Path(os.environ['FORMAT_OUTPUT']).write_text(json.dumps(results,indent=2))
