// Studio Orbit — UIKit controls in front of the Blender Metal surface.
#ifdef ORBIT_PORTABLE
#import "Surface.h"
#else
#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <QuartzCore/QuartzCore.h>
#import <ARKit/ARKit.h>
#endif
#define API __attribute__((visibility("default")))
#define R CGRectMake
#include "Movie.inc"
#define T(en,ar) (arabic ? @ar : @en)
static BOOL arabic;
static UIColor *ink(double a){return [UIColor colorWithRed:.047 green:.054 blue:.075 alpha:a];}
static UIColor *amber(void){return [UIColor colorWithRed:1 green:.47 blue:.12 alpha:1];}
static UIColor *white(void){return UIColor.whiteColor;}
static void motion(double seconds,void (^block)(void)){
    if(UIAccessibilityIsReduceMotionEnabled()){block();return;}
    [UIView animateWithDuration:seconds delay:0 options:(1<<2)|(1<<1) animations:block completion:nil];
}
static UILabel *caption(UIView *v,CGRect r,NSString *title){
    UILabel *l=[[UILabel alloc]initWithFrame:r];
    l.text=title;l.textAlignment=1;l.textColor=white();
    l.font=[UIFont systemFontOfSize:14 weight:.28];l.adjustsFontSizeToFitWidth=YES;
    [v addSubview:l];return l;
}
@interface OrbitKey:UIButton
@property(copy) NSString *command;
@end
@implementation OrbitKey @end

@interface OrbitHUD:UIView<UIDocumentPickerDelegate>{
    UIView *surface,*chrome,*sheet,*handle,*ruler,*track,*cursor,*toast;
    UILabel *value,*counter,*tip;
    NSMutableArray *events;
    UISelectionFeedbackGenerator *selection;
    ARSession *session;
    NSInteger mode,axis,tool,orientation;
    BOOL exporting,menu,add,fold,muted,snap,left,recording,playing,hasObject,portrait,tracking;
    double xPos,yPos,frame,first,last,previous,lastTick,until,anchor,rate,stamp,startTime;
    NSString *text,*name;
    OrbitKey *recordButton;
    NSMutableArray *marks;
}
-(const char*)next;
-(void)show:(NSString*)message kind:(int)kind;
-(void)state:(const double*)a title:(NSString*)s;
-(void)put:(NSString*)s;
-(int)pose:(double*)p;
@end
@implementation OrbitHUD
-(instancetype)initWithFrame:(CGRect)r{
    if(!(self=[super initWithFrame:r]))return nil;
    arabic=[[NSLocale.preferredLanguages firstObject] hasPrefix:@"ar"];
    muted=[NSUserDefaults.standardUserDefaults boolForKey:@"OrbitMute"];
    left=[NSUserDefaults.standardUserDefaults boolForKey:@"OrbitLeft"];
    self.autoresizingMask=18;
    events=[NSMutableArray new];marks=[NSMutableArray new];selection=[UISelectionFeedbackGenerator new];last=250;rate=24;
    surface=[[UIView alloc]initWithFrame:self.bounds];surface.autoresizingMask=18;[self addSubview:surface];
    UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc]initWithTarget:self action:@selector(pick:)];
    UITapGestureRecognizer *dbl=[[UITapGestureRecognizer alloc]initWithTarget:self action:@selector(focus:)];
    dbl.numberOfTapsRequired=2;[tap requireGestureRecognizerToFail:dbl];
    [surface addGestureRecognizer:tap];[surface addGestureRecognizer:dbl];
    UIPanGestureRecognizer *one=[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(pan:)];
    one.maximumNumberOfTouches=1;[surface addGestureRecognizer:one];
    UIPanGestureRecognizer *two=[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(pan:)];
    two.minimumNumberOfTouches=2;two.maximumNumberOfTouches=2;[surface addGestureRecognizer:two];
    [surface addGestureRecognizer:[[UIPinchGestureRecognizer alloc]initWithTarget:self action:@selector(zoom:)]];
    return self;
}
-(void)put:(NSString*)s{
    if(events.count>=96){
        [events removeAllObjects];
        [events addObject:@"cancel"];
    }
    [events addObject:s];
}
-(const char*)next{
    if(!events.count)return 0;
    text=events[0];[events removeObjectAtIndex:0];return text.UTF8String;
}
-(void)pulse:(int)kind{
    if(muted)return;
    if(!kind){[selection selectionChanged];[selection prepare];}
    else if(kind>=3)[[UINotificationFeedbackGenerator new] notificationOccurred:kind-3];
    else [[[UIImpactFeedbackGenerator alloc]initWithStyle:kind==1?3:1] impactOccurredWithIntensity:kind==1?.58:.88];
}
-(UIView*)glass:(CGRect)r{
    UIView *v=[[UIView alloc]initWithFrame:r];
    v.layer.cornerRadius=fmin(27,r.size.height/2);v.clipsToBounds=YES;
    [chrome addSubview:v];
    if(UIAccessibilityIsReduceTransparencyEnabled())v.backgroundColor=ink(1);
    else{
        UIGlassEffect *fx=[UIGlassEffect effectWithStyle:0];fx.tintColor=ink(.66);
        UIVisualEffectView *bg=[[UIVisualEffectView alloc]initWithEffect:fx];
        bg.frame=v.bounds;bg.userInteractionEnabled=NO;[v addSubview:bg];
    }
    return v;
}
-(OrbitKey*)key:(UIView*)v at:(CGRect)r symbol:(NSString*)sf label:(NSString*)label cmd:(NSString*)s on:(BOOL)on{
    OrbitKey *b=[[OrbitKey alloc]initWithFrame:r];
    b.command=s;b.layer.cornerRadius=fmin(22,r.size.height/2);
    b.accessibilityLabel=label;
    b.backgroundColor=on?amber():UIColor.clearColor;b.tintColor=on?ink(1):white();
    b.titleLabel.font=[UIFont systemFontOfSize:14 weight:.3];b.titleLabel.adjustsFontSizeToFitWidth=YES;
    [b setTitleColor:b.tintColor forState:0];
    if(sf && [UIImage systemImageNamed:sf])[b setImage:[UIImage systemImageNamed:sf] forState:0];else [b setTitle:label forState:0];
    [b addTarget:self action:@selector(press:) forControlEvents:1];
    [b addTarget:self action:@selector(releaseKey:) forControlEvents:64|128|256|32];
    [b addTarget:self action:@selector(action:) forControlEvents:64];
    [v addSubview:b];return b;
}
-(void)press:(OrbitKey*)b{[selection prepare];motion(.09,^{b.transform=CGAffineTransformMakeScale(.91,.91);});}
-(void)releaseKey:(OrbitKey*)b{motion(.16,^{b.transform=CGAffineTransformIdentity;});}
-(void)safeAreaInsetsDidChange{[super safeAreaInsetsDidChange];[self rebuild];}
-(void)layoutSubviews{
    [super layoutSubviews];
    if(!chrome || chrome.bounds.size.width!=self.bounds.size.width || chrome.bounds.size.height!=self.bounds.size.height)[self rebuild];
}
-(void)rebuild{
    [chrome removeFromSuperview];chrome=[[UIView alloc]initWithFrame:self.bounds];
    [self addSubview:chrome];
    // The viewport receives gestures through the same root, outside chrome.
    [surface removeFromSuperview];[chrome addSubview:surface];surface.frame=self.bounds;
    handle=nil;ruler=nil;track=nil;counter=nil;cursor=nil;recordButton=nil;value=nil;sheet=nil;
    [marks removeAllObjects];
    UIEdgeInsets insets=self.safeAreaInsets;
    double l=insets.left+10,t=insets.top+8,w=self.bounds.size.width-l-insets.right-10,h=self.bounds.size.height-t-insets.bottom-8;
    double r=l+w,b=t+h,c=l+w/2;
    BOOL wide=w>h;
    UIView *opts=[self glass:R(l,t,48,48)];
    [self key:opts at:R(2,2,44,44) symbol:fold?@"arrow.down.right.and.arrow.up.left":@"ellipsis" label:fold?T("Show","إظهار"):T("Menu","خيارات") cmd:@"menu" on:menu];
    if(fold)return;
    UIView *m=[self glass:R(c-70,t,140,48)];
    NSArray *modes=@[@"cube",@"video",@"timeline.selection"];
    NSArray *titles=@[T("Scene","المشهد"),T("Camera","الكاميرا"),T("Timeline","التحريك")];
    for(int i=0;i<3;i++)[self key:m at:R(4+i*44,2,44,44) symbol:modes[i] label:titles[i] cmd:@[@"scene",@"camera",@"time"][i] on:i==mode];
    UIView *undo=[self glass:R(r-92,t,92,48)];
    [self key:undo at:R(2,2,44,44) symbol:@"arrow.uturn.backward" label:T("Undo","تراجع") cmd:@"undo" on:NO];
    [self key:undo at:R(46,2,44,44) symbol:@"arrow.uturn.forward" label:T("Redo","إعادة") cmd:@"redo" on:NO];
    double rail=wide?(left?l:r-52):c-112;
    if(mode==0){
        double y=wide?t+(h-224)/2:b-52;
        y=fmax(y,t+50);
        UIView *bar=[self glass:R(rail,y,wide?52:224,wide?224:52)];
        NSArray *icons=@[@"move.3d",@"rotate.3d",@"arrow.up.left.and.arrow.down.right",@"scope",@"plus"];
        NSArray *labels=@[T("Move","تحريك"),T("Rotate","تدوير"),T("Scale","الحجم"),T("Frame selection","تركيز"),T("Add","إضافة")];
        for(int i=0;i<5;i++)[self key:bar at:R(wide?4:2+44*i,wide?2+44*i:4,44,44) symbol:icons[i] label:labels[i] cmd:@[@"move",@"rotate",@"scale",@"focus",@"add"][i] on:i==tool];
        if(hasObject){
            handle=[self glass:R(0,0,52,52)];
            handle.backgroundColor=amber();
            [handle addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(drag:)]];
            UILabel *grip=caption(handle,handle.bounds,@[@"✥",@"↻",@"↗"][tool]);grip.font=[UIFont systemFontOfSize:27 weight:.35];
            grip.textColor=ink(1);handle.isAccessibilityElement=YES;
            handle.accessibilityLabel=labels[tool];
            double width=fmin(430,w-(wide?125:0));
            UIView *d=[self glass:R(c-width/2,b-(wide?50:112),width,50)];
            for(int i=0;i<3;i++)[self key:d at:R(3+44*i,3,44,44) symbol:nil label:@[@"X",@"Y",@"Z"][i] cmd:@[@"X",@"Y",@"Z"][i] on:axis==i];
            ruler=[[UIView alloc]initWithFrame:R(136,2,width-218,46)];
            [d addSubview:ruler];
            for(int i=-6;i<=6;i++){
                double height=i==0?24:i%3?8:15;
                UIView *tick=[[UIView alloc]initWithFrame:R((width-218)/2+i*(width-225)/13,23-height/2,i==0?3:1,height)];
                tick.backgroundColor=i==0?amber():white();[ruler addSubview:tick];
            }
            [ruler addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(drag:)]];
            OrbitKey *number=[self key:d at:R(width-81,3,78,44) symbol:nil label:T("Value","القيمة") cmd:@"number" on:NO];
            value=caption(number,number.bounds,@"");value.backgroundColor=ink(1);value.layer.cornerRadius=22;value.clipsToBounds=YES;
            number.accessibilityLabel=T("Enter value","إدخال قيمة");
        }
    }else if(mode==1){
        UIView *lens=[self glass:R(c-115,b-50,230,50)];
        for(int i=0;i<4;i++)[self key:lens at:R(3+i*56,3,56,44) symbol:nil label:@[@"24",@"35",@"50",@"85"][i] cmd:@[@"lens 24",@"lens 35",@"lens 50",@"lens 85"][i] on:NO];
        double x=left?l:r-68;
        double y=t+h/2;
        UIView *rec=[self glass:R(x,y-34,68,68)];
        recordButton=[self key:rec at:R(6,6,56,56) symbol:recording?@"stop.fill":@"record.circle" label:recording?T("Stop","إيقاف"):T("Record","تسجيل") cmd:@"record" on:NO];
        recordButton.backgroundColor=[UIColor colorWithRed:1 green:.16 blue:.14 alpha:1];recordButton.layer.cornerRadius=28;
        UIView *a=[self glass:R(left?r-62:l,y-72,62,144)];
        [self key:a at:R(2,3,58,44) symbol:nil label:portrait?@"9:16":@"16:9" cmd:@"aspect" on:NO];
        [self key:a at:R(2,50,58,44) symbol:@"viewfinder" label:T("Track phone","تتبّع الهاتف") cmd:@"track" on:session!=nil];
        [self key:a at:R(2,97,58,44) symbol:@"diamond.fill" label:T("Keyframe","مفتاح حركة") cmd:@"key" on:NO];
        counter=caption([self glass:R(c-78,t+54,156,34)],R(4,0,148,34),@"");
    }else{
        double tw=fmin(w,740),y=b-116;
        UIView *tl=[self glass:R(c-tw/2,y,tw,116)];
        for(int i=0;i<4;i++)[self key:tl at:R(5+i*45,3,44,44) symbol:@[@"backward.end.fill",playing?@"pause.fill":@"play.fill",@"forward.end.fill",@"diamond.fill"][i] label:@[T("Back","السابق"),T("Play or pause","تشغيل أو إيقاف"),T("Next","التالي"),T("Keyframe","مفتاح حركة")][i] cmd:@[@"prev",@"play",@"next",@"key"][i] on:i==3];
        counter=caption(tl,R(190,4,tw-250,42),@"");
        [self key:tl at:R(tw-55,3,52,44) symbol:nil label:@"MP4" cmd:@"movie" on:NO];
        track=[[UIView alloc]initWithFrame:R(15,51,tw-30,57)];[tl addSubview:track];
        for(int i=0;i<=40;i++){
            UIView *tick=[[UIView alloc]initWithFrame:R((tw-31)*i/40,1,1,i%5?6:13)];
            tick.backgroundColor=white();[track addSubview:tick];
        }
        UIView *line=[[UIView alloc]initWithFrame:R(0,32,tw-30,2)];line.backgroundColor=amber();[track addSubview:line];
        cursor=[[UIView alloc]initWithFrame:R(0,1,3,53)];cursor.backgroundColor=white();[track addSubview:cursor];
        [track addGestureRecognizer:[[UITapGestureRecognizer alloc]initWithTarget:self action:@selector(scrub:)]];
        [track addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(scrub:)]];
    }
    if(menu){
        UIButton *outside=[[UIButton alloc]initWithFrame:chrome.bounds];[outside addTarget:self action:@selector(closeMenu) forControlEvents:64];[chrome addSubview:outside];
        NSArray *commands=add?@[@"cube",@"sphere",@"light",@"newcam",@"duplicate",@"hide",@"reveal",@"delete"]:@[@"open",@"save",@"share",@"render",@"snap",@"haptics",@"left",@"fold"];
        NSArray *icons=add?@[@"cube",@"globe",@"lightbulb",@"video",@"plus.square.on.square",@"eye.slash",@"eye",@"trash"]:@[@"folder",@"square.and.arrow.down",@"square.and.arrow.up",@"camera.aperture",@"magnet",@"waveform",@"hand.raised",@"arrow.up.left.and.arrow.down.right"];
        NSArray *labels=add?@[T("Cube","مكعب"),T("Sphere","كرة"),T("Light","ضوء"),T("Camera","كاميرا"),T("Copy","نسخ"),T("Hide","إخفاء"),T("Reveal","إظهار"),T("Delete","حذف")]:@[T("Open copy","فتح نسخة"),T("Save copy","حفظ نسخة"),T("Share","مشاركة"),T("PNG","صورة PNG"),T("Snap","محاذاة"),T("Haptics","الاهتزاز"),T("Left hand","اليسرى"),T("Focus","تفرّغ")];
        double sw=fmin(w,344),sh=fmin(h-10,294),rh=(sh-12)/4;
        sheet=[self glass:R(wide?l:c-sw/2,wide?t+5:b-sh,sw,sh)];
        for(int i=0;i<8;i++){
            double cw=(sw-12)/2;
            NSInteger col=arabic?1-i%2:i%2;
            OrbitKey *k=[self key:sheet at:R(7+col*cw,7+i/2*rh,cw-2,rh-2) symbol:icons[i] label:labels[i] cmd:commands[i] on:!add&&((i==4&&snap)||(i==5&&!muted)||(i==6&&left))];
            [k setTitle:[NSString stringWithFormat:@"  %@",labels[i]] forState:0];
        }
        sheet.alpha=0;sheet.transform=CGAffineTransformMakeScale(.96,.96);
        motion(.2,^{self->sheet.alpha=1;self->sheet.transform=CGAffineTransformIdentity;});
    }
    [self update];
    if(exporting){
        exporting=NO;
        [self progress:0 total:0];
    }
}
-(void)update{
    if(handle){
        handle.hidden=xPos<0||xPos>1||yPos<0||yPos>1;
        handle.center=CGPointMake(xPos*self.bounds.size.width,(1-yPos)*self.bounds.size.height);
        if(![value.text isEqualToString:name]){value.text=name;value.superview.accessibilityValue=name;}
    }
    if(mode==2){
        counter.text=[NSString stringWithFormat:@"%.0f / %.0f  ·  %.2g fps",frame,last,rate];
        cursor.center=CGPointMake((frame-first)/fmax(last-first,1)*track.bounds.size.width,26);
    }else if(mode==1){
        if(recording)counter.text=[NSString stringWithFormat:@"●  %.1fs   ·   %.2g fps",stamp-startTime,rate];
        else counter.text=session?(tracking?T("Tracking","تتبّع نشط"):T("Finding position…","جارٍ التتبع…")):name;
    }
    if(toast&&CACurrentMediaTime()>until){[toast removeFromSuperview];toast=nil;}
}
-(void)state:(const double*)a title:(NSString*)s{
    frame=a[0];first=a[1];last=a[2];rate=a[3];xPos=a[4];yPos=a[5];
    BOOL changed=hasObject!=(BOOL)a[6]||portrait!=(BOOL)a[7]||playing!=(BOOL)a[8];
    hasObject=a[6];portrait=a[7];playing=a[8];name=s;
    if(changed)[self rebuild];
    if(mode==2){
        NSInteger n=(NSInteger)a[9];
        while(marks.count<(NSUInteger)n){
            UIView *dot=[[UIView alloc]initWithFrame:R(0,0,9,9)];dot.layer.cornerRadius=4.5;dot.backgroundColor=white();[track addSubview:dot];[marks addObject:dot];
        }
        for(NSUInteger i=0;i<marks.count;i++){
            UIView *dot=marks[i];dot.hidden=i>=(NSUInteger)n;
            if(!dot.hidden)dot.center=CGPointMake((a[10+i]-first)/fmax(1,last-first)*track.bounds.size.width,33);
        }
    }
    [self update];
}
-(void)show:(NSString*)message kind:(int)kind{
    [toast removeFromSuperview];
    double w=fmin(300,self.bounds.size.width-28);
    toast=[self glass:R((self.bounds.size.width-w)/2,self.safeAreaInsets.top+65,w,46)];
    caption(toast,R(10,1,w-20,44),message);toast.userInteractionEnabled=NO;
    until=CACurrentMediaTime()+2.5;
    if(kind)[self pulse:kind];
}
-(void)progress:(int)current total:(int)total{
    if(current<0){
        exporting=NO;
        [self rebuild];
        return;
    }
    if(!exporting){
        exporting=YES;
        sheet=[self glass:R((self.bounds.size.width-266)/2,self.safeAreaInsets.top+60,266,54)];
        [self key:sheet at:R(216,5,44,44) symbol:@"xmark" label:T("Cancel","إلغاء") cmd:@"cancelMovie" on:NO];
        tip=caption(sheet,R(8,4,206,46),@"");
    }
    tip.text=[NSString stringWithFormat:@"MP4   ·   %d / %d",current,total];
}
-(void)closeMenu{menu=NO;[self rebuild];}
-(void)pick:(UITapGestureRecognizer*)g{
    if(mode==1||fold)return;
    CGPoint p=[g locationInView:self];
    [self put:[NSString stringWithFormat:@"pick %.6f %.6f",p.x/self.bounds.size.width,1-p.y/self.bounds.size.height]];
}
-(void)focus:(UITapGestureRecognizer*)g{if(mode!=1)[self put:@"focus"];}
-(void)pan:(UIPanGestureRecognizer*)g{
    if(session||g.state>3)return;
    CGPoint p=[g translationInView:self];if(g.state==1){anchor=0;previous=0;}
    [self put:[NSString stringWithFormat:@"%@ %.4f %.4f",g.minimumNumberOfTouches==2?@"pan":@"orbit",p.x-anchor,p.y-previous]];
    anchor=p.x;previous=p.y;
}
-(void)zoom:(UIPinchGestureRecognizer*)g{
    if(session||g.state>3)return;
    if(g.state==1)previous=1;
    [self put:[NSString stringWithFormat:@"zoom %.6f",g.scale/fmax(.001,previous)]];previous=g.scale;
}
-(void)drag:(UIPanGestureRecognizer*)g{
    CGPoint p=[g translationInView:self];
    if(g.state==1){[self put:@"begin"];lastTick=0;[self pulse:1];}
    BOOL fine=g.view==ruler;
    double v=(fine?p.x*.15:axis==2?-p.y:p.x)/100;
    if(snap){double step=round(v*10);v=step/10;
        if(step!=lastTick && CACurrentMediaTime()-anchor>.08){[self pulse:0];anchor=CACurrentMediaTime();}lastTick=step;}
    if(g.state==1||g.state==2||g.state==3)[self put:[NSString stringWithFormat:@"change %.6f",v]];
    if(g.state>=3){[self put:g.state==3?@"commit":@"cancel"];[self pulse:1];}
}
-(void)scrub:(UIGestureRecognizer*)g{
    double pos=[g locationInView:track].x/track.bounds.size.width;
    double f=round(first+(last-first)*fmin(1,fmax(0,pos)));
    if(f!=frame){
        [self put:[NSString stringWithFormat:@"frame %.0f",f]];
        if(CACurrentMediaTime()-lastTick>.12){[self pulse:0];lastTick=CACurrentMediaTime();}
    }
}
-(void)documentPicker:(UIDocumentPickerViewController*)vc didPickDocumentsAtURLs:(NSArray*)urls{
    NSURL *url=urls.firstObject;
    if(url)[self put:[NSString stringWithFormat:@"open %@",url.path]];
}
-(void)share:(NSString*)path{
    UIActivityViewController *share=[[UIActivityViewController alloc]initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
    [self.window.rootViewController presentViewController:share animated:YES completion:nil];
}
-(void)numberEntry{
    UIAlertController *a=[UIAlertController alertControllerWithTitle:T("Axis value","قيمة المحور") message:name preferredStyle:1];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.keyboardType=2;}];
    [a addAction:[UIAlertAction actionWithTitle:T("Cancel","إلغاء") style:1 handler:nil]];
    __weak UIAlertController *weakAlert=a;
    [a addAction:[UIAlertAction actionWithTitle:T("Apply","تطبيق") style:0 handler:^(UIAlertAction *action){
        UITextField *field=weakAlert.textFields.firstObject;
        [self put:[NSString stringWithFormat:@"number %@",[field.text stringByReplacingOccurrencesOfString:@"," withString:@"."]]];
    }]];
    [self.window.rootViewController presentViewController:a animated:YES completion:nil];
}
-(void)halt{
    if(session)[self put:@"finish"];
    [session pause];session=nil;tracking=NO;
    if(recording){recording=NO;[self pulse:2];}
    [self rebuild];
}
-(void)action:(OrbitKey*)button{
    NSString *s=button.command;
#define IS(x) [s isEqualToString:@x]
    if(exporting){if(IS("cancelMovie"))[self put:s];return;}
    if(IS("movie")){
        UIAlertController *alert=[UIAlertController alertControllerWithTitle:T("Render silent MP4?","تصدير فيديو صامت؟") message:T("720p · Keep Studio open. Rendering may take several minutes.","720p · أبقِ التطبيق مفتوحًا. قد يستغرق التصيير عدة دقائق.") preferredStyle:1];
        [alert addAction:[UIAlertAction actionWithTitle:T("Cancel","إلغاء") style:1 handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:T("Export","تصدير") style:0 handler:^(UIAlertAction *a){[self put:@"movie"];}]];
        [self.window.rootViewController presentViewController:alert animated:YES completion:nil];
        return;
    }
    if(session && !IS("record") && (recording||(!IS("track")&&!IS("scene")&&!IS("time")&&!IS("camera")&&![s hasPrefix:@"lens "]&&!IS("aspect")))){[self show:T("Stop tracking first","أوقف التتبع أولًا") kind:4];return;}
    BOOL wasOpen=menu;
    if(!IS("record")&&!IS("haptics"))[self pulse:0];
    if(IS("menu")||IS("add")){
        if(fold)fold=NO;else{menu=!menu;add=IS("add");}
    }else if(IS("time")||IS("scene")||IS("camera")){
        if(session)[self halt];
        mode=IS("scene")?0:IS("camera")?1:2;[self put:s];
    }else if(IS("move")||IS("rotate")||IS("scale")){
        tool=IS("move")?0:IS("rotate")?1:2;[self put:s];
    }else if(IS("X")||IS("Y")||IS("Z")){
        axis=IS("X")?0:IS("Y")?1:2;[self put:s];
    }else if(IS("number")){[self numberEntry];return;}
    else if(IS("track")||IS("record")){
        if(recording|| (IS("track")&&session)){[self halt];return;}
        if(!session){
            if(!ARWorldTrackingConfiguration.isSupported){[self show:T("AR unavailable","التتبّع غير متاح") kind:4];return;}
            session=[ARSession new];orientation=self.window.windowScene.interfaceOrientation;
            [session runWithConfiguration:[ARWorldTrackingConfiguration new]];
            stamp=0;anchor=CACurrentMediaTime();[self put:@"track"];
            [self show:T("Move slowly, then tap Record","حرّك الهاتف ببطء ثم اضغط التسجيل") kind:0];
        }else if(tracking){
            recording=YES;startTime=stamp;[self put:@"record"];[self pulse:2];
        }else [self show:T("Waiting for tracking","بانتظار ثبات التتبع") kind:0];
    }else{
        menu=NO;
        if(IS("left")){left=!left;[NSUserDefaults.standardUserDefaults setBool:left forKey:@"OrbitLeft"];}
        else if(IS("haptics")){muted=!muted;[NSUserDefaults.standardUserDefaults setBool:muted forKey:@"OrbitMute"];if(!muted)[self pulse:1];}
        else if(IS("snap"))snap=!snap;
        else if(IS("fold"))fold=YES;
        else if(IS("open")){
            UIDocumentPickerViewController *vc=[[UIDocumentPickerViewController alloc]initForOpeningContentTypes:@[[UTType typeWithIdentifier:@"public.data"]] asCopy:YES];
            vc.delegate=self;[self.window.rootViewController presentViewController:vc animated:YES completion:nil];
        }else if(IS("delete")){
            UIAlertController *alert=[UIAlertController alertControllerWithTitle:T("Delete selected?","حذف التحديد؟") message:nil preferredStyle:1];
            [alert addAction:[UIAlertAction actionWithTitle:T("Cancel","إلغاء") style:1 handler:nil]];
            [alert addAction:[UIAlertAction actionWithTitle:T("Delete","حذف") style:2 handler:^(UIAlertAction *a){[self put:@"delete"];}]];
            [self.window.rootViewController presentViewController:alert animated:YES completion:nil];
        }else{
            [self put:s];
            if(!wasOpen)return;
        }
    }
    [self rebuild];
    if(IS("scene")||IS("camera")||IS("time")){
        chrome.alpha=.75;
        motion(.18,^{self->chrome.alpha=1;});
    }
#undef IS
}
-(int)pose:(double*)p{
    if(!session)return 0;
    ARFrame *f=session.currentFrame;
    if(self.window.windowScene.interfaceOrientation!=orientation||UIApplication.sharedApplication.applicationState==2||
       (recording&&(!f||f.camera.trackingState!=2||f.timestamp-stamp>.25||CACurrentMediaTime()-stamp>.4))||
       ((!f||f.camera.trackingState!=2)&&CACurrentMediaTime()-anchor>12)){
        [self halt];[self show:T("Tracking interrupted","انقطع التتبع") kind:4];return 0;
    }
    tracking=f&&f.camera.trackingState==2;
    if(!tracking||f.timestamp<=stamp)return 0;
    anchor=CACurrentMediaTime();stamp=f.timestamp;p[0]=stamp;
    matrix_float4x4 view=[f.camera viewMatrixForOrientation:orientation];
    for(int i=0;i<16;i++)p[i+1]=view.columns[i/4][i%4];
    return 1;
}
@end
static OrbitHUD *hud;
API int orbit_start(void){
    if(!NSThread.isMainThread)return 0;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    UIWindow *w=UIApplication.sharedApplication.keyWindow;
    if(!w)w=UIApplication.sharedApplication.windows.firstObject;
#pragma clang diagnostic pop
    if(!w.rootViewController||w.bounds.size.width<1)return 0;
    if(!hud){hud=[[OrbitHUD alloc]initWithFrame:w.bounds];[w addSubview:hud];[hud setNeedsLayout];}
    return 1;
}
API void orbit_end(void){[hud halt];[hud removeFromSuperview];hud=nil;}
API const char *orbit_next(void){return [hud next];}
API void orbit_state(const double *p,const char *s){[hud state:p title:[NSString stringWithUTF8String:s]];}
API int orbit_pose(double *p){return [hud pose:p];}
API void orbit_note(const char *s,int kind){[hud show:[NSString stringWithUTF8String:s] kind:kind];}
API void orbit_share(const char *s){[hud share:[NSString stringWithUTF8String:s]];}

API void orbit_progress(int n,int total){[hud progress:n total:total];}
