#pragma once
#ifdef __cplusplus
extern "C" {
#endif
typedef struct { double zoom,x,y; } Pose;
typedef struct {double a,b,speed; int aspect,moving; Pose from,to;} Edit;
typedef struct {double x,y,w,h;} Box;
typedef struct {Box media,transport,timeline,options,tools;} Layout;
double limit(double x,double low,double high);
Edit fresh(double duration);
void normalize(Edit *edit,double duration,double fps);
void sizeFor(int aspect,double w,double h,int *ow,int *oh);
Box cropAt(Edit e,double time,double w,double h,double vw,double vh);
Layout layoutFor(double w,double h,double ar);
#ifdef __cplusplus
}
#endif
