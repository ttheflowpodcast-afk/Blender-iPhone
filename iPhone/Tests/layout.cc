#include <initializer_list>
#include "../Core/Edit.h"
#include <cassert>
#include <cmath>
#include <cstdio>
int main(){
    int checks=0;
    for(auto v:{Box{0,0,390,763},Box{0,0,750,369},Box{0,0,375,647},Box{0,0,667,320},Box{0,0,320,528}}){
        for(int ratio=0;ratio<4;ratio++){
            int w,h;sizeFor(ratio,768,432,&w,&h);
            Layout l=layoutFor(v.w,v.h,double(w)/h);
            Box arr[]={l.media,l.transport,l.timeline,l.options,l.tools};
            for(auto a:arr){
                assert(a.w>0&&a.h>=44&&a.x>=0&&a.y>=0&&a.x+a.w<=v.w+.01&&a.y+a.h<=v.h+.01);
            }
            for(int i=0;i<5;i++)for(int j=i+1;j<5;j++){
                Box a=arr[i],b=arr[j];assert(a.x+a.w<=b.x+.01||b.x+b.w<=a.x+.01||a.y+a.h<=b.y+.01||b.y+b.h<=a.y+.01);
            }
            Edit e=fresh(3);e.moving=1;e.to={3,1,-1};
            for(int f=0;f<=72;f++){
                Box a=cropAt(e,f/24.,768,432,w,h);
                Box b=cropAt(e,f/24.,768,432,l.media.w,l.media.h);
                assert(a.x<=.01&&a.y<=.01&&a.x+a.w>=w-.01&&a.y+a.h>=h-.01);
                assert(fabs(a.x/w-b.x/l.media.w)<1e-6&&fabs(a.y/h-b.y/l.media.h)<1e-6);
                ++checks;
            }
        }
    }
    Edit e=fresh(.01);e.a=5;e.b=-1;normalize(&e,.01,24);assert(e.a==0&&e.b==.01);
    printf("Layout, crop bounds and export parity: %d cases passed\n",checks);
}
