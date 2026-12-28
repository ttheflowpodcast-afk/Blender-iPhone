// Design review board: use tested phone geometry and the actual bundled poster.
// Illustrative symbols and material fills. Not a UIKit screenshot.
#include "../Core/Edit.h"
#include <cstdio>
using namespace std;
void rect(double x,double y,double w,double h,double r,const char*col){
    printf("<rect x='%g' y='%g' width='%g' height='%g' rx='%g' fill='%s'/>",x,y,w,h,r,col);
}
void txt(double x,double y,const char*s,int size,const char*col="#f5f5f7",int weight=500){
    printf("<text text-anchor='middle' x='%g' y='%g' font-family='Noto Sans Arabic,DejaVu Sans' font-size='%d' fill='%s' font-weight='%d'>%s</text>",x,y,size,col,weight,s);
}
void pic(Box b,int id,const char*name="Solar.jpg",double radius=14){
    printf("<clipPath id='c%d'><rect x='%g' y='%g' width='%g' height='%g' rx='%g'/></clipPath><image clip-path='url(#c%d)' x='%g' y='%g' width='%g' height='%g' preserveAspectRatio='xMidYMid slice' xlink:href='%s'/>",id,b.x,b.y,b.w,b.h,radius,id,b.x,b.y,b.w,b.h,name);
}
int main(){
    const char *muted="#a8abb5",*fg="#fff",*bg="#0a0b0e",*accent="#ffa34e",*slate="#23242a";
    printf("<svg xmlns='http://www.w3.org/2000/svg' xmlns:xlink='http://www.w3.org/1999/xlink' width='910' height='1410'>");
    rect(0,0,910,1410,0,"#16181e");
    txt(455,47,"M A D A R     /     i P h o n e   1 6 e     •     L A Y O U T    S T U D Y",15,muted);
    printf("<g transform='translate(46 80)'>");
    rect(0,0,390,844,44,bg);
    printf("<g transform='translate(0 47)'>");
    pic({334,8,40,40},1,"Mark.png",12);
    txt(297,36,"مدار",22,fg,700);
    rect(16,5,46,46,23,slate);txt(39,35,"☷",22);
    txt(327,94,"لقطاتي",30,fg,700);
    pic({16,114,358,259},2,"Solar.jpg",26);
    rect(234,126,128,29,14,"#181a21");txt(298,146,"BLENDER  5.3.1",12);
    rect(26,310,338,53,26,"#191c22");rect(32,316,41,41,21,accent);txt(53,343,"▶",17,bg);
    txt(288,333,"العقدة الشمسية",16,fg,700);txt(286,352,"لقطة تجريبية  ·  24 fps",12,muted);
    txt(302,417,"المشاريع الأخيرة",18,fg,700);
    txt(195,519,"▤",26,accent);txt(195,556,"أضف لقطة إلى مدار",17);txt(195,581,"ملف MP4 أو MOV من تطبيق الملفات",13,muted);
    rect(16,701,358,54,27,accent);txt(195,734,"＋ استيراد لقطة",17,bg,700);
    printf("</g></g>");
    for(int k=0;k<2;k++){
        double w=k?750:390,h=k?369:763;
        printf("<g transform='translate(%d %d)'>",k?33:474,k?967:80);
        rect(0,0,k?844:390,k?390:844,44,bg);
        printf("<g transform='translate(%d %d)'>",k?47:0,k?0:47);
        Layout l=layoutFor(w,h,k?16./9:9./16);
        rect(12,5,85,46,23,accent);txt(54,34,"تصدير",15,bg,700);
        rect(w-58,5,46,46,23,slate);txt(w-35,38,"›",28,fg);
        txt(w/2+20,24,"العقدة الشمسية",17,fg,700);txt(w/2+20,43,k?"1920 × 1080   ·   1×":"1080 × 1920   ·   1×",12,muted);
        pic(l.media,10+k);
        Box t=l.transport;
        txt(t.x+44,t.y+30,"00:00.78",14);txt(t.x+t.w/2,t.y+31,"▶",21);
        txt(t.x+t.w-109,t.y+31,"↶",21);txt(t.x+t.w-67,t.y+31,"↷",21,muted);txt(t.x+t.w-22,t.y+31,"⛶",19);
        t=l.timeline;
        rect(t.x,t.y,t.w,t.h,12,accent);
        for(int i=0;i<8;i++)pic({t.x+14+i*(t.w-28)/8,t.y+3,(t.w-28)/8+.2,t.h-6},30+10*k+i,"Solar.jpg",0);
        rect(t.x+t.w*.39,t.y,3,t.h,1.5,fg);
        rect(t.x+6,t.y+22,2,20,1,bg);rect(t.x+t.w-8,t.y+22,2,20,1,bg);
        t=l.options;rect(t.x,t.y,t.w,t.h,23,slate);
        const char* names[]={"الأصل","9:16","16:9","1:1"};
        const char* tools[]={"الحركة","السرعة","الأبعاد","القص"};
        const char* icons[]={"✥","◷","▣","✂"};
        for(int i=0;i<4;i++){
            bool on=i==1+k;
            double x=t.x+t.w*(i+.5)/4;
            if(on)rect(x-t.w/8,t.y+1,t.w/4,44,22,accent);
            txt(x,t.y+29,names[i],14,on?bg:fg);
        }
        t=l.tools;rect(t.x,t.y,t.w,t.h,25,slate);
        for(int i=0;i<4;i++){
            double x=t.x+t.w*(i+.5)/4;
            if(i==2)rect(x-t.w/8+2,t.y+3,t.w/4-4,44,18,"#49372c");
            txt(x,t.y+(k?32:23),icons[i],20,i==2?accent:fg);
            if(!k)txt(x,t.y+40,tools[i],11,i==2?accent:fg);
        }
        printf("</g></g>");
    }
    printf("</svg>");
}
