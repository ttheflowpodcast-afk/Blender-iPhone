#include "Edit.h"
namespace blender {
#include "Easing.inc"
}
static double minOf(double a,double b){return a<b?a:b;}
static double maxOf(double a,double b){return a>b?a:b;}
double limit(double v,double a,double b){return v>=a?(v<=b?v:b):a;}
Edit fresh(double d){return {0,d,1,0,0,{1,0,0},{1,0,0}};}
static void clampPose(Pose &p){
    p.zoom=limit(p.zoom,1,4);
    p.x=limit(p.x,-1,1);
    p.y=limit(p.y,-1,1);
}
void normalize(Edit *e,double duration,double fps){
    double gap=minOf(duration,1/limit(fps,1,120));
    e->a=limit(e->a,0,duration-gap);
    e->b=limit(e->b,e->a+gap,duration);
    e->speed=limit(e->speed,.25,3);
    if(e->aspect<0||e->aspect>3)e->aspect=0;
    clampPose(e->from);
    clampPose(e->to);
}
void sizeFor(int aspect,double w,double h,int *ow,int *oh){
    double ratio=aspect==1?9./16:aspect==2?16./9:aspect==3?1.:w/h;
    double wide=ratio>=1?1920:1080;
    double high=ratio>=1?1080:1920;
    wide=minOf(wide,high*ratio);
    *ow=2*(int)maxOf(1.,wide/2+.5);
    *oh=2*(int)maxOf(1.,wide/ratio/2+.5);
}
static Box fit(Pose p,double w,double h,double vw,double vh){
    double scale=maxOf(vw/w,vh/h)*p.zoom;
    return {(vw-w*scale)*(1-p.x)*.5,(vh-h*scale)*(1-p.y)*.5,w*scale,h*scale};
}
Box cropAt(Edit e,double time,double w,double h,double vw,double vh){
    Box a=fit(e.from,w,h,vw,vh);
    if(!e.moving)return a;
    Box b=fit(e.to,w,h,vw,vh);
    double t=limit((time-e.a)/maxOf(.000001,e.b-e.a),0,1);
    double k=blender::BLI_easing_cubic_ease_in_out(t,0,1,1);
    return {a.x+(b.x-a.x)*k,a.y+(b.y-a.y)*k,a.w+(b.w-a.w)*k,a.h+(b.h-a.h)*k};
}
// All frame coordinates are relative to the safe area.
Layout layoutFor(double w,double h,double ar){
    bool wide=w>h;
    double side=wide?limit(w*.29,216,280):0;
    double mw=w-24-side,mh=h-(wide?126:310);
    double width=minOf(mw,mh*ar),height=width/ar;
    double left=wide?w-side+3:12,tw=wide?side-15:w-24;
    return {{12+(mw-width)/2,64+(mh-height)/2,width,height},
            {12,wide?h-58:h-240,mw,48},
            {left,wide?72:h-185,tw,64},
            {left,wide?146:h-109,tw,46},
            {left,h-54,tw,50}};
}
