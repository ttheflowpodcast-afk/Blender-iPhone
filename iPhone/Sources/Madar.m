#import "Platform.h"
BOOL arabic;
@interface Tool:UIButton
@property(copy) NSString *cmd;
@end
@implementation Tool @end

static UIView *panel(UIView *parent,CGRect r,UIColor *color,double radius){
    UIView *v=[[UIView alloc]initWithFrame:r];v.backgroundColor=color;
    v.layer.cornerRadius=radius;v.clipsToBounds=YES;[parent addSubview:v];return v;
}
static UIView *glass(UIView *parent,CGRect r){
    UIView *shell=panel(parent,r,rgb(32,33,39,.90),fmin(r.size.height/2,26));
    if(!UIAccessibilityIsReduceTransparencyEnabled()){
        shell.backgroundColor=UIColor.clearColor;
        UIGlassEffect *g=[UIGlassEffect effectWithStyle:0];g.tintColor=rgb(28,29,34,.73);
        UIVisualEffectView *fx=[[UIVisualEffectView alloc]initWithEffect:g];fx.frame=shell.bounds;
        fx.userInteractionEnabled=NO;[shell addSubview:fx];
    }
    return shell;
}
static UILabel *label(UIView *v,CGRect r,NSString *s,double pts,double weight,UIColor *color,int alignment){
    UILabel *a=[[UILabel alloc]initWithFrame:r];a.text=s;
    a.textColor=color;a.font=[UIFont systemFontOfSize:pts weight:weight];a.textAlignment=alignment;
    a.adjustsFontSizeToFitWidth=YES;[v addSubview:a];return a;
}
static UIImageView *picture(UIView *v,CGRect r,UIImage *image){
    UIImageView *iv=[[UIImageView alloc]initWithFrame:r];iv.image=image;iv.contentMode=2;
    iv.clipsToBounds=YES;[v addSubview:iv];return iv;
}
static UIImage *symbol(NSString *key,double size){
    return [UIImage systemImageNamed:key withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:5]];
}
static void glyph(UIView *v,CGRect r,NSString *key,UIColor *tint){
    UIImageView *iv=picture(v,r,symbol(key,20));iv.contentMode=1;iv.tintColor=tint;
}
static NSString *textPreference(NSString *key){
    id value=[prefs() objectForKey:key];
    return [value isKindOfClass:NSString.class]?value:nil;
}
static NSString *titleFor(NSString *key){
    if([key isEqualToString:@"demo"])return T("Solar Knot","العقدة الشمسية");
    return textPreference([@"title." stringByAppendingString:key])?:key;
}
static void onMain(void(^block)(void)){[NSOperationQueue.mainQueue addOperationWithBlock:block];}

@interface MadarViewController:UIViewController<UIDocumentPickerDelegate>{
    UIView *page,*canvas,*track,*range,*scrubber,*bar,*veil,*grid;
    UILabel *timeLabel,*endLabel,*hint,*progressText,*zoomText;
    Tool *play,*undo,*redo;
    NSOperationQueue *jobs;
    AVPlayer *player;
    AVPlayerLayer *video;
    AVAssetExportSession *writer;
    NSTimer *timer;
    Shot *shot;
    UISelectionFeedbackGenerator *feedback;
    NSMutableArray *clips;
    NSArray *stills;
    double width,height,stamp,x0,y0,position,lastPulse,initial,anchor;
    NSInteger pane,edge,drag,serial;
    BOOL quiet,playing,full,busy;
    Edit history[40],gesture;
    int count,index;
    Layout layout;
}
@end
@implementation MadarViewController
-(void)viewDidLoad{
    [super viewDidLoad];self.view.backgroundColor=ink();self.view.overrideUserInterfaceStyle=2;
    arabic=[[NSLocale.preferredLanguages firstObject] hasPrefix:@"ar"];
    quiet=[prefs() boolForKey:@"silent"];
    feedback=[UISelectionFeedbackGenerator new];
    jobs=[NSOperationQueue new];jobs.maxConcurrentOperationCount=1;
    NSArray *existing=[prefs() objectForKey:@"clips"];
    clips=[NSMutableArray new];
    if([existing isKindOfClass:NSArray.class]){
        for(NSUInteger i=0;i<existing.count;i++){
            NSString *key=existing[i];
            if(![key isKindOfClass:NSString.class]||![key.lastPathComponent isEqualToString:key])continue;
            NSString *ext=key.pathExtension.lowercaseString;
            if([ext isEqualToString:@"mp4"]||[ext isEqualToString:@"mov"])[clips addObject:key];
        }
    }
}
-(void)viewDidAppear:(BOOL)animated{
    [super viewDidAppear:animated];
    if(!timer)timer=[NSTimer scheduledTimerWithTimeInterval:1./30 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
}
-(void)viewDidDisappear:(BOOL)animated{
    [super viewDidDisappear:animated];
    [timer invalidate];timer=nil;
    if(playing)[self pause];
}
-(void)dealloc{[timer invalidate];}
-(void)pulse:(int)n{
    if(quiet)return;
    if(!n){[feedback selectionChanged];[feedback prepare];}
    else if(n<3)[[[UIImpactFeedbackGenerator alloc]initWithStyle:n==1?3:1] impactOccurredWithIntensity:n==1?.6:.85];
    else [[UINotificationFeedbackGenerator new] notificationOccurred:n==3?0:2];
}
-(void)press:(Tool*)b{if(!quiet)[feedback prepare];animate(.09,^{b.transform=CGAffineTransformMakeScale(.95,.95);});}
-(void)unpress:(Tool*)b{animate(.17,^{b.transform=CGAffineTransformIdentity;});}
-(Tool*)button:(UIView*)v rect:(CGRect)r cmd:(NSString*)cmd icon:(NSString*)sf title:(NSString*)title active:(BOOL)active{
    Tool *b=[[Tool alloc]initWithFrame:r];b.cmd=cmd;b.accessibilityLabel=title;
    b.tintColor=active?ink():paper();b.backgroundColor=active?amber():UIColor.clearColor;
    b.layer.cornerRadius=fmin(r.size.height,r.size.width)*.5;
    [b setTitleColor:b.tintColor forState:0];b.titleLabel.font=[UIFont systemFontOfSize:15 weight:.33];
    b.titleLabel.adjustsFontSizeToFitWidth=YES;
    UIImage *im=sf?symbol(sf,19):nil;
    if(im)[b setImage:im forState:0];else [b setTitle:title forState:0];
    [b addTarget:self action:@selector(press:) forControlEvents:1];
    [b addTarget:self action:@selector(unpress:) forControlEvents:64|128|256|32];
    [b addTarget:self action:@selector(action:) forControlEvents:64];
    [v addSubview:b];return b;
}
-(void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];
    UIEdgeInsets s=self.view.safeAreaInsets;
    double x=s.left,y=s.top,w=self.view.bounds.size.width-s.left-s.right,h=self.view.bounds.size.height-s.top-s.bottom;
    if(w<=0||h<=0)return;
    BOOL limited=w<300||h<275||(w<=h&&h<470);
    if(limited){
        if(page&&width==0&&height==0)return;
        [page removeFromSuperview];
        page=panel(self.view,R(x,y,w,h),ink(),0);
        label(page,page.bounds,T("Rotate to continue","أدر الهاتف للمتابعة"),17,.3,paper(),1);
        width=height=0;
        return;
    }
    if(!page||x!=x0||y!=y0||width!=w||height!=h){
        width=w;height=h;x0=x;y0=y;
        [self rebuild:NO];
    }
}
-(void)rebuild:(BOOL)transition{
    [video removeFromSuperlayer];[page removeFromSuperview];
    page=panel(self.view,R(x0,y0,width,height),ink(),0);
    if(shot)[self editor];else [self library];
    if(busy)[self curtain];
    if(transition){
        page.alpha=.4;page.transform=CGAffineTransformMakeScale(.987,.987);
        animate(.21,^{self->page.alpha=1;self->page.transform=CGAffineTransformIdentity;});
    }
}
-(void)library{
    double w=width,h=height;
    BOOL landscape=w>h;
    int align=arabic?2:0;
    UIImageView *brand=picture(page,R(arabic?w-56:16,8,40,40),[UIImage imageNamed:@"Mark.png"]);
    brand.layer.cornerRadius=12;
    label(page,R(arabic?w-165:65,10,100,36),T("Madar","مدار"),23,.48,paper(),align);
    UIView *settings=glass(page,R(arabic?16:w-62,5,46,46));
    [self button:settings rect:R(1,1,44,44) cmd:@"settings" icon:@"slider.horizontal.3" title:T("Settings","الإعدادات") active:NO];
    double cw=landscape?floor(w*.50)-20:w-32,ch=landscape?h-80:limit(h*.34,170,304);
    double start=landscape?64:114;
    if(!landscape)label(page,R(18,58,w-36,48),T("My shots","لقطاتي"),32,.45,paper(),align);
    UIView *cover=panel(page,R(landscape&&arabic?w-cw-16:16,start,cw,ch),rgb(23,24,30,1),26);
    picture(cover,cover.bounds,[UIImage imageNamed:@"Solar.jpg"]);
    UIView *tag=glass(cover,R(arabic?cw-140:12,12,128,29));
    label(tag,tag.bounds,T("SAMPLE VIDEO","فيديو تجريبي"),11,.46,paper(),1);
    UIView *nameBar=glass(cover,R(10,ch-63,cw-20,53));
    double bw=cw-20;
    label(nameBar,R(arabic?58:16,3,bw-75,28),titleFor(@"demo"),17,.4,paper(),align);
    label(nameBar,R(arabic?58:16,28,bw-75,19),T("Sample   ·   24 fps","لقطة تجريبية   ·   24 fps"),12,.08,secondary(),align);
    UIView *dot=panel(nameBar,R(arabic?6:bw-47,6,41,41),amber(),20.5);
    glyph(dot,R(12,11,19,19),@"play.fill",ink());
    Tool *open=[self button:cover rect:cover.bounds cmd:@"demo" icon:nil title:titleFor(@"demo") active:NO];
    [open setTitle:@"" forState:0];
    double x=landscape?(arabic?16:cw+32):16;
    double listW=landscape?w-cw-48:w-32;
    double top=landscape?60:start+ch+18;
    label(page,R(x+2,top,listW-4,30),T("Recent projects","المشاريع الأخيرة"),19,.34,paper(),align);
    double room=h-top-109;
    UIScrollView *list=[[UIScrollView alloc]initWithFrame:R(x,top+34,listW,room)];
    [page addSubview:list];
    if(!clips.count){
        if(room>118)glyph(list,R(listW/2-16,room*.5-53,32,30),@"film.stack",amber());
        double middle=room*.5+(room>118?13:0);
        label(list,R(10,middle-25,listW-20,27),T("Bring a shot into Madar","أضف لقطة إلى مدار"),17,.29,paper(),1);
        label(list,R(6,middle+3,listW-12,23),T("MP4 or MOV from Files","ملف MP4 أو MOV من تطبيق الملفات"),14,.05,secondary(),1);
    }
    for(NSUInteger i=0;i<clips.count;i++){
        NSString *k=clips[i];
        UIView *row=panel(list,R(0,i*80,listW,72),rgb(25,26,31,1),18);
        UIImageView *thumb=picture(row,R(arabic?listW-88:8,8,80,56),[UIImage imageWithContentsOfFile:docs([k stringByAppendingString:@".jpg"])]);
        thumb.layer.cornerRadius=12;
        label(row,R(arabic?54:100,10,listW-154,29),titleFor(k),16,.3,paper(),align);
        label(row,R(arabic?54:100,39,listW-154,20),textPreference(F(@"info.%@",k)),12,.1,secondary(),align);
        Tool *item=[self button:row rect:R(arabic?48:0,0,listW-48,72) cmd:k icon:nil title:titleFor(k) active:NO];
        [item setTitle:@"" forState:0];
        Tool *more=[self button:row rect:R(arabic?2:listW-46,14,44,44) cmd:@"remove" icon:@"ellipsis" title:T("Manage","إدارة") active:NO];
        more.tag=i;
    }
    list.contentSize=(CGSize){listW,clips.count*80.};
    Tool *import=[self button:page rect:R(x,h-62,listW,54) cmd:@"import" icon:nil title:T("＋  Import shot","＋  استيراد لقطة") active:YES];
    import.titleLabel.font=[UIFont systemFontOfSize:17 weight:.4];
}
-(void)editor{
    double w=width,h=height;
    Edit e=shot.edit;
    int ow,oh;sizeFor(e.aspect,shot.w,shot.h,&ow,&oh);
    layout=layoutFor(w,h,(double)ow/oh);
    Box m=layout.media;
    if(full){double k=fmin(w/ow,h/oh);m=(Box){(w-ow*k)*.5,(h-oh*k)*.5,ow*k,oh*k};}
    canvas=panel(page,box(m),rgb(16,16,18,1),full?0:16);
    [canvas.layer addSublayer:video];
    [canvas addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(adjust:)]];
    [canvas addGestureRecognizer:[[UIPinchGestureRecognizer alloc]initWithTarget:self action:@selector(adjust:)]];
    UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc]initWithTarget:self action:@selector(togglePlay:)];
    [canvas addGestureRecognizer:tap];
    grid=panel(canvas,canvas.bounds,UIColor.clearColor,0);grid.userInteractionEnabled=NO;grid.hidden=YES;
    for(int i=1;i<=2;i++){
        panel(grid,R(m.w*i/3,0,.75,m.h),rgb(255,255,255,.48),0);
        panel(grid,R(0,m.h*i/3,m.w,.75),rgb(255,255,255,.48),0);
    }
    if(full){
        UIView *g=glass(page,R(10,6,46,46));
        [self button:g rect:R(1,1,44,44) cmd:@"full" icon:@"arrow.down.right.and.arrow.up.left" title:T("Exit full screen","إغلاق ملء الشاشة") active:NO];
        [self sync];return;
    }
    UIView *back=glass(page,R(arabic?w-58:12,5,46,46));
    [self button:back rect:R(1,1,44,44) cmd:@"back" icon:@"chevron.backward" title:T("Projects","المشاريع") active:NO];
    [self button:page rect:R(arabic?12:w-97,5,85,46) cmd:@"export" icon:nil title:T("Export","تصدير") active:YES];
    double mid=arabic?106:65,usable=w-171;
    label(page,R(mid,4,usable,26),titleFor(shot.key),17,.39,paper(),1);
    label(page,R(mid,29,usable,18),F(@"%d × %d   ·   %.2g×",ow,oh,e.speed),12,.12,secondary(),1);
    UIView *transport=panel(page,box(layout.transport),UIColor.clearColor,0);
    double tw=layout.transport.w;
    timeLabel=label(transport,R(0,2,tw*.5-26,44),@"",14,.22,paper(),0);
    play=[self button:transport rect:R(tw*.5-23,1,46,46) cmd:@"play" icon:@"play.fill" title:T("Play or pause","تشغيل أو إيقاف") active:NO];
    undo=[self button:transport rect:R(tw-132,2,44,44) cmd:@"undo" icon:@"arrow.uturn.backward" title:T("Undo","تراجع") active:NO];
    redo=[self button:transport rect:R(tw-88,2,44,44) cmd:@"redo" icon:@"arrow.uturn.forward" title:T("Redo","إعادة") active:NO];
    if(tw<316){redo.hidden=YES;undo.frame=R(tw-88,2,44,44);}
    [self button:transport rect:R(tw-44,2,44,44) cmd:@"full" icon:@"arrow.up.left.and.arrow.down.right" title:T("Full screen","ملء الشاشة") active:NO];
    double gap=layout.transport.y-m.y-m.h;
    if(gap>=52){
        NSArray *tips=@[T("Drag the orange edges to trim","اسحب الطرفين البرتقاليين لقص اللقطة"),
                         T("Pinch to zoom, drag to frame","قرّب بإصبعين واسحب لضبط الإطار"),
                         T("Choose a playback speed","اختر سرعة التشغيل والتصدير"),
                         T("Set the framing at the start and end","اضبط التأطير عند البداية والنهاية")];
        label(page,R(16,m.y+m.h+12,w-32,27),tips[pane],14,.1,secondary(),1);
    }
    [self filmstrip];[self controls];[self sync];
}
-(void)filmstrip{
    track=panel(page,box(layout.timeline),rgb(32,33,39,1),14);
    double w=track.bounds.size.width;
    for(int i=0;i<8;i++){
        UIImage *img=i<(int)stills.count?stills[i]:nil;
        picture(track,R(10+i*(w-20)/8.,6,(w-20)/8.+.4,52),img);
    }
    for(int i=0;i<=24;i++)panel(track,R(14+(w-28)*i/24,0,1,i%6?3:6),rgb(255,255,255,.62),0);
    range=panel(track,R(0,0,w,64),UIColor.clearColor,11);
    range.layer.borderColor=amber().CGColor;range.layer.borderWidth=2.5;
    for(int i=0;i<2;i++){
        UIView *tab=panel(range,R(i?w-14:0,0,14,64),amber(),0);
        tab.autoresizingMask=i?1:4;
        panel(tab,R(6,22,2,20),ink(),1);
    }
    scrubber=panel(track,R(10,3,3,58),paper(),1.5);
    range.userInteractionEnabled=NO;scrubber.userInteractionEnabled=NO;
    [track addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(scrub:)]];
    [track addGestureRecognizer:[[UITapGestureRecognizer alloc]initWithTarget:self action:@selector(scrub:)]];
}
-(void)controls{
    UIView *options=glass(page,box(layout.options));double w=layout.options.w;
    Edit e=shot.edit;
    if(pane==0){
        [self button:options rect:R(2,1,44,44) cmd:@"prev" icon:@"backward.frame.fill" title:T("Previous frame","الإطار السابق") active:NO];
        [self button:options rect:R(w-46,1,44,44) cmd:@"next" icon:@"forward.frame.fill" title:T("Next frame","الإطار التالي") active:NO];
        endLabel=label(options,R(48,2,w-96,42),@"",14,.22,paper(),1);
    }else if(pane==1||pane==2){
        NSArray *list=pane==1?@[T("Original","الأصل"),@"9:16",@"16:9",@"1:1"]:@[@"0.5×",@"1×",@"1.5×",@"2×"];
        for(int i=0;i<4;i++){
            Tool *k=[self button:options rect:R(2+i*(w-4)/4.,1,(w-4)/4.,44) cmd:pane==1?@"aspect":@"speed" icon:nil title:list[i] active:pane==1?e.aspect==i:e.speed==(i+1)*.5];
            k.tag=i;
        }
    }else{
        [self button:options rect:R(2,1,(w-48)/2,44) cmd:@"from" icon:nil title:T("Start","البداية") active:!edge];
        [self button:options rect:R(w/2-22,1,(w-48)/2,44) cmd:@"to" icon:nil title:T("End","النهاية") active:edge];
        [self button:options rect:R(w-46,1,44,44) cmd:@"reset" icon:@"arrow.counterclockwise" title:T("Reset framing","ضبط التأطير") active:NO];
    }
    bar=glass(page,box(layout.tools));double size=(bar.bounds.size.width-8)/4;
    for(int i=0;i<4;i++){
        int j=arabic?3-i:i;
        NSArray *icons=@[@"scissors",@"aspectratio",@"speedometer",@"move.3d"];
        NSArray *titles=@[T("Trim","القص"),T("Aspect","الأبعاد"),T("Speed","السرعة"),T("Motion","الحركة")];
        Tool *k=[self button:bar rect:R(4+j*size,3,size,44) cmd:@"pane" icon:icons[i] title:titles[i] active:NO];
        k.tag=i;
        if(pane==i){k.tintColor=amber();k.backgroundColor=rgb(255,158,72,.15);}
        if(size>=76){
            [k setImage:nil forState:0];
            glyph(k,R(size/2-10,4,20,20),icons[i],k.tintColor);
            label(k,R(4,24,size-8,17),titles[i],11,.28,k.tintColor,1);
            k.layer.cornerRadius=18;
        }
    }
}
-(void)sync{
    Edit e=shot.edit;
    double w=canvas.bounds.size.width,h=canvas.bounds.size.height;
    Box c=cropAt(e,position,shot.w,shot.h,w,h);
    [CATransaction begin];[CATransaction setDisableActions:YES];video.frame=box(c);[CATransaction commit];
    if(full)return;
    double tw=track.bounds.size.width-28;
    double x=14+tw*e.a/shot.duration,y=14+tw*e.b/shot.duration;
    range.frame=R(x-14,0,y-x+28,64);
    scrubber.frame=R(12+tw*position/shot.duration,3,3,58);
    timeLabel.text=clockText((position-e.a)/e.speed);
    if(pane==0)endLabel.text=F(@"%@  ·  %.2g fps",clockText((e.b-e.a)/e.speed),shot.fps);
    redo.enabled=index<count-1;undo.enabled=index>0;
    undo.alpha=undo.enabled?1:.32;redo.alpha=redo.enabled?1:.32;
    [play setImage:symbol(playing?@"pause.fill":@"play.fill",23) forState:0];
}
-(void)seek:(double)t{
    position=limit(t,shot.edit.a,shot.edit.b);
    double last=fmax(shot.edit.a,shot.edit.b-.5/shot.fps);
    [player seekToTime:timeAt(fmin(position,last)) toleranceBefore:timeAt(0) toleranceAfter:timeAt(0)];
    [self sync];
}
-(void)pause{
    playing=NO;[player pause];[self sync];
}
-(void)togglePlay:(id)sender{
    if(busy)return;
    if(playing){[self pause];return;}
    if(position>=shot.edit.b-.51/shot.fps)[self seek:shot.edit.a];
    [player playImmediatelyAtRate:(float)shot.edit.speed];playing=YES;stamp=CACurrentMediaTime();[self sync];
}
-(void)tick:(NSTimer*)t{
    if(writer)progressText.text=F(@"%@   %.0f%%",T("Exporting","تصدير"),writer.progress*100.);
    if(!shot||!playing)return;
    double seconds=CMTimeGetSeconds(player.currentTime);
    if(!(seconds>=0))return;
    if(seconds>=shot.edit.b-.016*shot.edit.speed||(CACurrentMediaTime()-stamp>.75&&player.rate==0)){
        [self pause];[self seek:shot.edit.b];
    }else{position=limit(seconds,shot.edit.a,shot.edit.b);[self sync];}
}
-(void)commit{
    if(index==39){for(int i=1;i<40;i++)history[i-1]=history[i];index--;}
    history[++index]=shot.edit;count=index+1;[shot save];[self sync];
}
-(void)scrub:(UIGestureRecognizer*)g{
    if(busy)return;
    double x=[g locationInView:track].x,tw=track.bounds.size.width-28;
    BOOL tap=[g isKindOfClass:UITapGestureRecognizer.class];
    if(tap||g.state==1){
        [self pause];gesture=shot.edit;
        double d0=fabs(x-(7+tw*gesture.a/shot.duration)),d1=fabs(x-(21+tw*gesture.b/shot.duration));
        drag=tap||fmin(d0,d1)>22?0:d0<d1?1:2;
        initial=position;
        if(drag)[self pulse:1];
    }
    double t=(x-14)/tw*shot.duration;
    if(g.state>=4){shot.edit=gesture;[self seek:initial];return;}
    if(drag){
        double dx=[(UIPanGestureRecognizer*)g translationInView:track].x/tw*shot.duration;
        Edit e=gesture;
        if(drag==1)e.a=limit(round((e.a+dx)*shot.fps)/shot.fps,0,fmax(0,e.b-1/shot.fps));
        else e.b=limit(round((e.b+dx)*shot.fps)/shot.fps,fmin(e.a+1/shot.fps,shot.duration),shot.duration);
        normalize(&e,shot.duration,shot.fps);shot.edit=e;
        t=drag==1?e.a:e.b;
    }else t=round(t*shot.fps)/shot.fps;
    if(CACurrentMediaTime()-lastPulse>.095&&fabs(position-t)>.5/shot.fps){lastPulse=CACurrentMediaTime();[self pulse:0];}
    [self seek:t];
    if(g.state==3&&drag){[self commit];[self pulse:1];}
}
-(void)adjust:(UIGestureRecognizer*)g{
    if(busy||full)return;
    if(g.state==1){
        [self pause];gesture=shot.edit;initial=position;grid.hidden=NO;
        if(gesture.moving)[self seek:edge?gesture.b:gesture.a];
    }
    if(g.state>=4){grid.hidden=YES;shot.edit=gesture;[self seek:initial];return;}
    Edit e=gesture;
    Pose *p=(edge&&e.moving)?&e.to:&e.from;
    if([g isKindOfClass:UIPinchGestureRecognizer.class])p->zoom*=((UIPinchGestureRecognizer*)g).scale;
    else{
        CGPoint delta=[(UIPanGestureRecognizer*)g translationInView:canvas];
        double w=canvas.bounds.size.width,h=canvas.bounds.size.height;
        Box b=cropAt(e,position,shot.w,shot.h,w,h);
        if(b.w>w+.5)p->x+=2*delta.x/(b.w-w);
        if(b.h>h+.5)p->y+=2*delta.y/(b.h-h);
    }
    normalize(&e,shot.duration,shot.fps);
    shot.edit=e;[self sync];
    if(g.state==3){grid.hidden=YES;[self commit];[self pulse:1];}
}
-(void)alert:(NSString*)title body:(NSString*)message{
    UIAlertController *a=[UIAlertController alertControllerWithTitle:title message:message preferredStyle:1];
    [a addAction:[UIAlertAction actionWithTitle:T("OK","حسنًا") style:0 handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
-(void)choose:(NSString*)title detail:(NSString*)detail options:(NSArray*)labels run:(void(^)(NSInteger))callback{
    UIAlertController *a=[UIAlertController alertControllerWithTitle:title message:detail preferredStyle:1];
    for(NSUInteger i=0;i<labels.count;i++)[a addAction:[UIAlertAction actionWithTitle:labels[i] style:0 handler:^(UIAlertAction *act){callback(i);}]];
    [a addAction:[UIAlertAction actionWithTitle:T("Cancel","إلغاء") style:1 handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
-(void)action:(Tool*)button{
    NSString *cmd=button.cmd;
#define IS(s) [cmd isEqualToString:@s]
    if(busy){if(IS("cancel"))[writer cancelExport];return;}
    if(IS("settings")){
        [self choose:T("Madar","مدار") detail:T("Offline clip editor. The sample was rendered with Blender 5.3.1. Opening 3D .blend files is not supported.","محرر لقطات محلي. صُيّرت العيّنة في Blender 5.3.1. فتح ملفات المشاهد ثلاثية الأبعاد غير متاح في هذه النسخة.") options:@[quiet?T("Enable haptics","تشغيل الاهتزاز"):T("Disable haptics","إيقاف الاهتزاز"),T("Reset sample","استعادة العينة الأصلية")] run:^(NSInteger i){
            if(i==0){self->quiet=!self->quiet;[prefs() setBool:self->quiet forKey:@"silent"];[self pulse:2];}
            else [prefs() removeObjectForKey:keyFor(@"demo")];
        }];return;
    }
    if(IS("remove")){
        if(button.tag<0||(NSUInteger)button.tag>=clips.count)return;
        NSString *k=clips[button.tag];
        UIAlertController *a=[UIAlertController alertControllerWithTitle:T("Remove local copy?","حذف النسخة المحلية؟") message:titleFor(k) preferredStyle:1];
        [a addAction:[UIAlertAction actionWithTitle:T("Cancel","إلغاء") style:1 handler:nil]];
        [a addAction:[UIAlertAction actionWithTitle:T("Remove","حذف") style:2 handler:^(UIAlertAction *act){
            [self->clips removeObject:k];[prefs() setObject:self->clips forKey:@"clips"];
            [NSFileManager.defaultManager removeItemAtURL:file(docs(k)) error:0];
            [NSFileManager.defaultManager removeItemAtURL:file(docs(F(@"%@.jpg",k))) error:0];
            [prefs() removeObjectForKey:keyFor(k)];[prefs() removeObjectForKey:F(@"title.%@",k)];[prefs() removeObjectForKey:F(@"info.%@",k)];
            [self rebuild:YES];
        }]];[self presentViewController:a animated:YES completion:nil];return;
    }
    if(IS("import")){
        [self pulse:1];
        UIDocumentPickerViewController *vc=[[UIDocumentPickerViewController alloc]initForOpeningContentTypes:@[[UTType typeWithIdentifier:@"public.mpeg-4"],[UTType typeWithIdentifier:@"com.apple.quicktime-movie"]] asCopy:YES];
        vc.delegate=self;[self presentViewController:vc animated:YES completion:nil];return;
    }
    if(!shot){[self open:cmd imported:nil];return;}
    if(IS("play")){[self togglePlay:button];return;}
    BOOL resume=playing;[self pause];[self pulse:0];
    Edit e=shot.edit;
    if(IS("back")){
        [shot save];[jobs cancelAllOperations];serial++;[video removeFromSuperlayer];
        video=nil;player=nil;shot=nil;stills=nil;canvas=nil;grid=nil;range=nil;track=nil;
        [self rebuild:YES];return;
    }
    if(IS("export")){[self choose:T("Export","تصدير") detail:T("Save or share a new copy","حفظ أو مشاركة نسخة جديدة") options:@[T("Video · MP4","فيديو · MP4"),T("Current frame · PNG","الإطار الحالي · PNG")] run:^(NSInteger i){[self exportStill:i==1];}];return;}
    if(IS("full")){full=!full;[self rebuild:YES];if(resume)[self togglePlay:nil];return;}
    if(IS("prev")||IS("next")){[self seek:position+(IS("prev")?-1:1)/shot.fps];return;}
    if(IS("undo")||IS("redo")){
        index=(int)limit(index+(IS("undo")?-1:1),0,count-1);shot.edit=history[index];edge=0;
        [shot save];[self rebuild:NO];[self seek:position];return;
    }
    if(IS("pane")){pane=button.tag;if(pane==3){edge=0;[self seek:e.a];}}
    else if(IS("from")){edge=0;[self seek:e.a];}
    else{
        if(IS("aspect"))e.aspect=(int)button.tag;
        if(IS("speed"))e.speed=(button.tag+1)*.5;
        if(IS("reset")){edge=0;e.moving=0;e.to=e.from=(Pose){1,0,0};}
        if(IS("to")){
            if(!e.moving){e.to=e.from;e.to.zoom=limit(e.from.zoom*1.25,1,4);}
            e.moving=1;edge=1;
        }
        shot.edit=e;[self commit];if(edge)[self seek:e.b];
    }
    [self rebuild:NO];
#undef IS
}
-(void)documentPicker:(UIDocumentPickerViewController*)vc didPickDocumentsAtURLs:(NSArray*)urls{
    NSURL *url=urls.firstObject;if(!url)return;
    NSString *suffix=url.path.pathExtension.lowercaseString;
    NSString *k=[NSUUID.UUID.UUIDString stringByAppendingPathExtension:suffix];
    if(!k || busy)return;
    busy=YES;[self curtain];
    [jobs addOperationWithBlock:^{
        BOOL ok=[NSFileManager.defaultManager copyItemAtURL:url toURL:file(docs(k)) error:0];
        onMain(^{
            [self->veil removeFromSuperview];self->veil=nil;self->busy=NO;
            if(ok)[self open:k imported:url.path.lastPathComponent.stringByDeletingPathExtension];
            else [self alert:T("Could not import","تعذر الاستيراد") body:T("Check device storage","تحقق من المساحة المتاحة")];
        });
    }];
}
-(void)open:(NSString*)key imported:(NSString*)title{
    if(busy)return;
    busy=YES;[self curtain];
    [jobs addOperationWithBlock:^{
        Shot *loaded=[Shot open:key];
        onMain(^{
            [self->veil removeFromSuperview];self->veil=nil;self->busy=NO;
            [self showShot:loaded key:key imported:title];
        });
    }];
}
-(void)showShot:(Shot*)loaded key:(NSString*)key imported:(NSString*)title{
    shot=loaded;
    if(!shot){
        if(title)[NSFileManager.defaultManager removeItemAtURL:file(docs(key)) error:0];
        [self pulse:4];[self alert:T("Cannot open clip","تعذر فتح اللقطة") body:T("Use a local MP4 or MOV video.","اختر فيديو MP4 أو MOV محليًا.")];return;
    }
    if(title){
        [prefs() setObject:title forKey:F(@"title.%@",key)];
        [prefs() setObject:F(@"%@   ·   %.2g fps",clockText(shot.duration),shot.fps) forKey:F(@"info.%@",key)];
        [clips insertObject:key atIndex:0];[prefs() setObject:clips forKey:@"clips"];
    }
    index=0;count=1;history[0]=shot.edit;
    position=shot.edit.a;edge=pane=0;playing=full=NO;
    player=[AVPlayer playerWithURL:shot.url];video=[AVPlayerLayer playerLayerWithPlayer:player];
    video.videoGravity=AVLayerVideoGravityResizeAspectFill;
    [self rebuild:YES];[self seek:position];[self pulse:1];
    NSInteger token=++serial;
    Shot *target=shot;
    [jobs addOperationWithBlock:^{
        AVAssetImageGenerator *gen=[AVAssetImageGenerator assetImageGeneratorWithAsset:target.asset];
        gen.appliesPreferredTrackTransform=YES;gen.maximumSize=(CGSize){240,240};
        NSMutableArray *imgs=[NSMutableArray new];
        for(int i=0;i<8;i++){
            CGImageRef cg=[gen copyCGImageAtTime:timeAt(target.duration*(i+.25)/8) actualTime:0 error:0];
            if(cg){[imgs addObject:[UIImage imageWithCGImage:cg]];CGImageRelease(cg);}
        }
        onMain(^{
            if(token!=self->serial)return;
            if(title&&imgs.count)[UIImageJPEGRepresentation(imgs[0],.85) writeToFile:docs(F(@"%@.jpg",key)) atomically:YES];
            self->stills=imgs;
            if(!self->full&&self->track){
                for(NSUInteger i=0;i<imgs.count&&i<8&&i<self->track.subviews.count;i++){
                    UIImageView *iv=self->track.subviews[i];
                    if([iv isKindOfClass:UIImageView.class])iv.image=imgs[i];
                }
            }
        });
    }];
}
-(void)curtain{
    veil=panel(page,page.bounds,rgb(2,3,6,.74),0);
    UIView *v=glass(veil,R(width/2-136,height/2-58,272,116));
    progressText=label(v,R(12,8,248,52),T("Preparing…","جارٍ التحضير…"),18,.35,paper(),1);
    if(writer)[self button:v rect:R(56,60,160,46) cmd:@"cancel" icon:nil title:T("Cancel","إلغاء") active:NO];
}
-(void)finished:(NSURL*)out success:(BOOL)ok cancelled:(BOOL)cancelled{
    [veil removeFromSuperview];veil=nil;writer=nil;busy=NO;
    if(!ok){
        [NSFileManager.defaultManager removeItemAtURL:out error:0];
        if(!cancelled){[self pulse:4];[self alert:T("Export failed","تعذر التصدير") body:T("Check the source and available storage.","تحقق من الملف والمساحة المتاحة.")];}
        return;
    }
    [self pulse:3];
    UIActivityViewController *share=[[UIActivityViewController alloc]initWithActivityItems:@[out] applicationActivities:nil];
    share.completionWithItemsHandler=^(NSString *type,BOOL done,NSArray *items,NSError *error){
        [NSFileManager.defaultManager removeItemAtURL:out error:0];
    };
    [self presentViewController:share animated:YES completion:nil];
}
-(void)exportStill:(BOOL)photo{
    NSURL *out=file([NSTemporaryDirectory() stringByAppendingPathComponent:F(@"Madar-%@.%@",NSUUID.UUID.UUIDString,photo?@"png":@"mp4")]);
    AVMutableVideoComposition *vc=nil;
    AVMutableComposition *mix=[shot compose:&vc];
    if(!mix){[self finished:out success:NO cancelled:NO];return;}
    busy=YES;
    if(photo){
        [self curtain];
        double second=limit((position-shot.edit.a)/shot.edit.speed,0,fmax(0,CMTimeGetSeconds(mix.duration)-1/shot.fps));
        [jobs addOperationWithBlock:^{
            AVAssetImageGenerator *g=[AVAssetImageGenerator assetImageGeneratorWithAsset:mix];g.videoComposition=vc;
            g.requestedTimeToleranceBefore=timeAt(1./self->shot.fps);
            g.requestedTimeToleranceAfter=timeAt(1./self->shot.fps);
            CGImageRef cg=[g copyCGImageAtTime:timeAt(second) actualTime:0 error:0];
            BOOL ok=NO;
            if(cg){ok=[UIImagePNGRepresentation([UIImage imageWithCGImage:cg]) writeToFile:out.path atomically:YES];CGImageRelease(cg);}
            onMain(^{[self finished:out success:ok cancelled:NO];});
        }];
    }else{
        writer=[[AVAssetExportSession alloc]initWithAsset:mix presetName:AVAssetExportPresetHighestQuality];
        if(!writer){[self finished:out success:NO cancelled:NO];return;}
        writer.videoComposition=vc;writer.outputFileType=AVFileTypeMPEG4;writer.outputURL=out;
        [self curtain];
        [writer exportAsynchronouslyWithCompletionHandler:^{
            onMain(^{NSInteger status=self->writer.status;[self finished:out success:status==3 cancelled:status==5];});
        }];
    }
}
-(void)onBackground{if(shot){[self pause];[shot save];}}
@end

@interface MadarApp:UIResponder<UIApplicationDelegate> @end
@implementation MadarApp @end
@interface MadarScene:UIResponder<UIWindowSceneDelegate>
@property(strong,nonatomic) UIWindow *window;
@end
@implementation MadarScene
-(void)scene:(UIScene*)scene willConnectToSession:(UISceneSession*)session options:(UISceneConnectionOptions*)options{
    self.window=[[UIWindow alloc]initWithWindowScene:(UIWindowScene*)scene];
    self.window.rootViewController=[MadarViewController new];
    [self.window makeKeyAndVisible];
}
-(void)sceneWillResignActive:(UIScene*)scene{[(MadarViewController*)self.window.rootViewController onBackground];}
@end
int main(int argc,char **argv){
    @autoreleasepool {return UIApplicationMain(argc,argv,nil,NSStringFromClass(MadarApp.class));}
}
