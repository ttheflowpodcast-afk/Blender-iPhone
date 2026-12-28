"""Exercise Cycles, exact timestamps, cancellation and restoration. No hardware encoder."""
import bpy,struct,tempfile,sys,os
from pathlib import Path
from phone_studio import movie, actions
scene=bpy.context.scene
scene.frame_start=5
scene.frame_end=7
scene.render.fps=24
scene.render.fps_base=1.001
initial=scene.frame_current
class Probe:
    def __init__(self):
        self.pts=[]
    def orbit_progress(self,*args):pass
    def movie_open(self,path,w,h):
        self.size=w,h
        return 1
    def movie_frame(self,path,pts):
        assert struct.unpack('>II',Path(os.fsdecode(path)).read_bytes()[16:24])==self.size
        self.pts.append(pts)
        return 1
    def movie_finish(self,end):
        self.end=end
    def movie_status(self):return 3
    def movie_clear(self):self.cleared=True
with tempfile.TemporaryDirectory() as root:
    movie.destination=lambda ext:Path(root)/('out'+ext)
    for size in [(160,90),(90,160)]:
        path=Path(root)/f'{size[0]}.png'
        actions.preview(path,samples=1,size=size)
        assert struct.unpack('>II',path.read_bytes()[16:24])==size
    probe=Probe()
    it=movie.export_movie(probe,scene)
    next(it)
    it.close()
    assert scene.frame_current==initial and probe.cleared
    probe=Probe()
    try:list(movie.export_movie(probe,scene))
    except RuntimeError as e:assert str(e)=='Video export failed'
    else:raise AssertionError('encoder failure missed')
    assert scene.frame_current==initial and probe.cleared
    assert probe.pts==[round(i*60000*scene.render.fps_base/24) for i in range(3)]
    assert probe.end==round(3*60000*scene.render.fps_base/24)
    print('RENDER_PASS',probe.size,probe.pts)
