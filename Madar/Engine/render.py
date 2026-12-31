from pathlib import Path
import os
import bpy
from .documents import finished, root


def capabilities(scene):
    # RenderSettings.engine is a dynamic enum. Its static RNA enum_items is incomplete.
    candidates=['CYCLES','BLENDER_EEVEE','BLENDER_WORKBENCH',scene.render.engine]
    candidates.extend(getattr(cls,'bl_idname','') for cls in bpy.types.RenderEngine.__subclasses__())
    engines={}
    for key in dict.fromkeys(candidates):
        if key:
            name=bpy.types.UILayout.enum_item_name(scene.render,'engine',key)
            if name:
                engines[key]=name
    return engines


def metal():
    try:
        prefs=bpy.context.preferences.addons['cycles'].preferences
        if 'METAL' not in [x[0] for x in prefs.get_device_types(bpy.context)]:
            return 'notBuilt'
        devices=prefs.get_devices_for_type('METAL')
        return 'detected' if any(d.type=='METAL' for d in devices) else 'noDevice'
    except Exception:
        return 'unavailable'


def settings(scene,engine,samples,outline=True,lighting='STUDIO',color='MATERIAL'):
    if engine not in capabilities(scene):
        raise ValueError('unavailable')
    if type(samples)!=int or not 1<=samples<=128:
        raise ValueError('range')
    params=[(scene.render,'engine',engine)]
    if engine=='CYCLES':
        params.append((scene.cycles,'samples',samples))
    elif engine=='BLENDER_EEVEE':
        params.append((scene.eevee,'taa_render_samples',samples))
    elif engine=='BLENDER_WORKBENCH':
        if lighting not in ('STUDIO','FLAT') or color not in ('MATERIAL','OBJECT','RANDOM'):
            raise ValueError('range')
        shade=scene.display.shading
        params.extend([(shade,'show_object_outline',bool(outline)),(shade,'light',lighting),
                       (shade,'color_type',color)])
    return params


def image(scene,destination,width,samples,engine='CYCLES',device='CPU',**options):
    """Use the registered engine offscreen. Never substitute CPU for an explicit Metal request."""
    if not scene.camera:
        raise ValueError("camera")
    if width not in (320,480,720,1080,1280,1920) or not 1<=samples<=128:
        raise ValueError("range")
    r=scene.render
    cycles=scene.cycles
    height=max(4,round(width*r.resolution_y/r.resolution_x/2)*2)
    if height>1920:
        raise ValueError("range")
    tmp=destination.with_suffix('.partial.png')
    params=settings(scene,engine,samples,**options)
    params.extend([(r,'resolution_percentage',100),(r,'resolution_x',width),(r,'resolution_y',height),
            (r,'use_compositing',False),(r,'use_sequencer',False),
            (r,'use_border',False),(r,'use_multiview',False),
            (r.image_settings,'file_format','PNG'),(r.image_settings,'color_depth','8')])
    if engine=='CYCLES':
        if device not in ('CPU','METAL','AUTO'):
            raise ValueError('unavailable')
        if device=='METAL':
            reason=metal()
            if reason!='detected':
                raise ValueError(reason)
            prefs=bpy.context.preferences.addons['cycles'].preferences
            devices=prefs.get_devices_for_type('METAL')
            params.extend([(prefs,'compute_device_type','METAL'),(prefs,'metalrt','OFF')])
            params.extend((d,'use',d.type=='METAL') for d in devices)
        params.extend([(cycles,'device','GPU' if device=='METAL' else 'CPU'),
                       (cycles,'use_denoising',False),(cycles,'use_adaptive_sampling',False)])
    original=[(owner,attr,getattr(owner,attr)) for owner,attr,v in params]
    try:
        for owner,attr,v in params:
            setattr(owner,attr,v)
        if engine=='CYCLES' and device=='METAL':
            if not any(d.type=='METAL' and d.use for d in devices) or any(
                    d.type=='CPU' and d.use for d in devices) or cycles.device!='GPU':
                raise ValueError('metal')
        finished(bpy.ops.render.render(write_still=False,scene=scene.name))
        bpy.data.images['Render Result'].save_render(filepath=str(tmp),scene=scene)
        with tmp.open('rb') as f:
            if f.read(8)!=b'\x89PNG\r\n\x1a\n':
                raise ValueError('render')
        if not intact(tmp,width,height):
            raise ValueError('render')
        os.replace(tmp,destination)
    except RuntimeError as exc:
        raise ValueError('metal' if engine=='CYCLES' and device=='METAL' else 'render') from exc
    finally:
        tmp.unlink(missing_ok=True)
        for owner,attr,v in reversed(original):
            setattr(owner,attr,v)


def intact(path,width,height):
    """Read and validate an existing checkpoint in bounded chunks before reusing it."""
    import struct
    import zlib
    if path.is_symlink() or not path.is_file() or path.stat().st_size>(40<<20):
        return False
    with path.open('rb') as f:
        if f.read(8)!=b'\x89PNG\r\n\x1a\n':
            return False
        data=False
        for i in range(8192):
            header=f.read(8)
            if len(header)!=8:
                return False
            size,kind=struct.unpack('>I4s',header)
            if i==0 and (kind!=b'IHDR' or size!=13):
                return False
            checksum=zlib.crc32(kind)
            if kind==b'IDAT':
                data=True
            while size:
                block=f.read(min(size,65536))
                if not block:
                    return False
                if i==0 and block[:8]!=struct.pack('>II',width,height):
                    return False
                checksum=zlib.crc32(block,checksum)
                size-=len(block)
            if f.read(4)!=struct.pack('>I',checksum):
                return False
            if kind==b'IEND':
                return data and not f.read(1)
    return False
