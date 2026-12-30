"""Rows contain monotonic seconds, xyz meters, and wxyz camera-to-world rotation."""
from mathutils import Vector,Quaternion
from math import isfinite,exp,floor

def resample(rows,start,units,fps,base,gain=1,smoothing=0,ground=False):
    if not 2<=len(rows)<=3600 or min(units,fps,base)<=0 or not 0<gain<=100:
        raise ValueError('Invalid take')
    origin,orientation,_=start.decompose()
    points=[]
    for r in rows:
        if len(r)!=8 or not all(isfinite(v) for v in r):
            raise ValueError('Invalid pose')
        time=r[0]
        p=Vector(r[1:4])
        q=Quaternion(r[4:])
        if abs(q.magnitude-1)>0.001:
            raise ValueError('Invalid rotation')
        q.normalize()
        if points:
            t,prev,rot=points[-1]
            if not 0<time-t<=.25:
                raise ValueError('Tracking interrupted')
            if rot.dot(q)<0:
                q.negate()
            if smoothing>0:
                alpha=1-exp(-(time-t)/smoothing)
                p=prev.lerp(p,alpha)
                q=rot.slerp(q,alpha)
        points.append((time,p,q))
    t0,p0,q0=points[0]
    inv=q0.inverted()
    count=1+floor((points[-1][0]-t0)*fps/base+1e-7)
    if count>3600:
        raise ValueError('Frame limit')
    keys=[]
    i=0
    for f in range(count):
        t=t0+f*base/fps
        while i+2<len(points) and points[i+1][0]<t:
            i+=1
        a,x,u=points[i]
        b,y,v=points[i+1]
        factor=max(0,min(1,(t-a)/(b-a)))
        relative=inv @ (x.lerp(y,factor)-p0)
        delta=orientation @ relative
        if ground:
            delta.z=0
        rotation=orientation @ inv @ u.slerp(v,factor)
        keys.append([f+1,*(origin+delta*(gain/units)),*rotation])
    return keys
