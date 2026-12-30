import os,sys,math
sys.path.insert(0,os.getcwd())
from Madar.Engine.motion import resample
from mathutils import Matrix,Quaternion,Vector
for axis in [(1,0,0),(0,1,0),(0,0,-1)]:
    for rate,base in [(24,1.001),(24,1),(25,1),(30,1),(60,1)]:
        rows=[]
        for i in range(61):
            t=i/60
            q=Quaternion((0,1,0),math.pi*t/2)
            if i%2:q.negate()
            rows.append([t,*(Vector(axis)*t),*q])
        keys=resample(rows,Matrix.Identity(4),.5,rate,base,2)
        assert len(keys)==1+int(rate/base)
        assert (Vector(keys[-1][1:4])-Vector(axis)*(4*(len(keys)-1)*base/rate)).length<1e-4
        if base==1:
            assert abs(Quaternion(keys[-1][4:]).angle-math.pi/2)<1e-4
        assert resample(rows,Matrix.Identity(4),1,rate,base,ground=True)[-1][3]==0
fixed=[[0,2,1,3,1,0,0,0],[.2,2,1,3,1,0,0,0]]
assert resample(fixed,Matrix.Identity(4),1,30,1)[-1][1:4]==[0,0,0]
for t in (0,-1,.5):
    fixed[1][0]=t
    try:resample(fixed,Matrix.Identity(4),1,30,1)
    except ValueError:continue
    raise AssertionError('Gap')
print('MOTION_PASS')
