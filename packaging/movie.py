"""Build H.264 with bounded memory, one Cycles render per timer turn."""
from time import monotonic
from pathlib import Path
from tempfile import TemporaryDirectory
from . import actions
from .viewport import destination


def export_movie(api,scene):
    if not scene.camera:
        raise ValueError("Add a camera first")
    start,end=scene.frame_start,scene.frame_end
    total=end-start+1
    fps=scene.render.fps/scene.render.fps_base
    if not 1<=total<=1800 or not 1<=fps<=120:
        raise ValueError("1–1800 frames, 1–120 fps")
    width,height=scene.render.resolution_x,scene.render.resolution_y
    factor=min(1280/max(width,height),720/min(width,height))
    size=tuple(max(4,round(n*factor/2)*2) for n in (width,height))
    dest=destination('.mp4')
    old=scene.frame_current
    complete=False
    try:
        api.orbit_progress(0,total)
        yield
        if not api.movie_open(bytes(dest),*size):
            raise RuntimeError('H.264 unavailable')
        with TemporaryDirectory() as folder:
            image=Path(folder)/'frame.png'
            for index in range(total):
                scene.frame_set(start+index)
                actions.preview(image,samples=2,size=size)
                deadline=monotonic()+20
                while True:
                    state=api.movie_frame(bytes(image),round(index*60000/fps))
                    if state==1:break
                    if state<0 or monotonic()>deadline:raise RuntimeError('Video frame failed')
                    yield
                image.unlink()
                api.orbit_progress(index+1,total)
                yield
        api.movie_finish(round(total*60000/fps))
        deadline=monotonic()+30
        while api.movie_status()==1 and monotonic()<deadline:yield
        if api.movie_status()!=2 or not dest.stat().st_size:raise RuntimeError('Video export failed')
        complete=True
    finally:
        api.movie_clear()
        if not complete:dest.unlink(missing_ok=True)
        scene.frame_set(old)
        api.orbit_progress(-1,0)
    api.orbit_note(b'MP4',3)
    api.orbit_share(bytes(dest))
