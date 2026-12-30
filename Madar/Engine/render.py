from pathlib import Path
import os
import bpy
from .documents import finished, root


def image(scene,destination,width,samples):
    """Render directly through Cycles, without invoking compositor or file output nodes."""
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
    params=[(r,'engine','CYCLES'),(r,'resolution_percentage',100),
            (r,'resolution_x',width),(r,'resolution_y',height),
            (r,'use_compositing',False),(r,'use_sequencer',False),
            (r,'use_border',False),(r,'use_multiview',False),
            (cycles,'device','CPU'),(cycles,'samples',samples),(cycles,'use_denoising',False),
            (cycles,'use_adaptive_sampling',False),(r.image_settings,'file_format','PNG'),
            (r.image_settings,'color_depth','8')]
    original=[(owner,attr,getattr(owner,attr)) for owner,attr,v in params]
    try:
        for owner,attr,v in params:
            setattr(owner,attr,v)
        finished(bpy.ops.render.render(write_still=False,scene=scene.name))
        bpy.data.images['Render Result'].save_render(filepath=str(tmp),scene=scene)
        with tmp.open('rb') as f:
            if f.read(8)!=b'\x89PNG\r\n\x1a\n':
                raise ValueError('render')
        os.replace(tmp,destination)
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
