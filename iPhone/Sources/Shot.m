#import "Platform.h"
static NSArray *values(Pose p){return @[@(p.zoom),@(p.x),@(p.y)];}
static Pose unpack(NSArray *a){return (Pose){[a[0] doubleValue],[a[1] doubleValue],[a[2] doubleValue]};}
static BOOL validEdit(NSArray *data){
    if(![data isKindOfClass:NSArray.class] || data.count!=7)return NO;
    for(int i=0;i<5;i++)if(![data[i] isKindOfClass:NSNumber.class])return NO;
    for(int i=5;i<=6;i++){
        NSArray *pose=data[i];
        if(![pose isKindOfClass:NSArray.class] || pose.count!=3)return NO;
        for(int j=0;j<3;j++)if(![pose[j] isKindOfClass:NSNumber.class])return NO;
    }
    return YES;
}
@implementation Shot
+(instancetype)open:(NSString*)key{
    Shot *s=[Shot new];s.key=key;
    NSString *path=source(key);
    if(!path||![NSFileManager.defaultManager fileExistsAtPath:path])return nil;
    s.url=file(path);s.asset=[AVURLAsset URLAssetWithURL:s.url options:nil];
    s.track=[s.asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if(!s.track)return nil;
    s.duration=CMTimeGetSeconds(s.asset.duration);
    if(!(s.duration>.001&&s.duration<86400))return nil;
    s.fps=s.track.nominalFrameRate>0?limit(s.track.nominalFrameRate,1,120):30;
    CGSize raw=s.track.naturalSize;
    CGRect rect=CGRectApplyAffineTransform(R(0,0,raw.width,raw.height),s.track.preferredTransform);
    s.w=rect.size.width;s.h=rect.size.height;
    if(!(s.w>1&&s.h>1&&s.w<=65536&&s.h<=65536))return nil;
    Edit e=fresh(s.duration);
    NSArray *a=[prefs() objectForKey:keyFor(key)];
    if(validEdit(a)){
        e=(Edit){[a[0] doubleValue],[a[1] doubleValue],[a[2] doubleValue],[a[3] intValue],
                 [a[4] intValue],unpack(a[5]),unpack(a[6])};
        normalize(&e,s.duration,s.fps);
    }
    s.edit=e;
    return s;
}
-(void)save{
    Edit e=self.edit;
    [prefs() setObject:@[@(e.a),@(e.b),@(e.speed),@(e.aspect),@(e.moving),values(e.from),values(e.to)] forKey:keyFor(self.key)];
}
-(CGAffineTransform)matrix:(double)time width:(int)w height:(int)h{
    CGAffineTransform t=self.track.preferredTransform;
    CGSize size=self.track.naturalSize;
    CGRect r=CGRectApplyAffineTransform(R(0,0,size.width,size.height),t);
    Box c=cropAt(self.edit,time,self.w,self.h,w,h);
    double k=c.w/self.w;
    return (CGAffineTransform){t.a*k,t.b*k,t.c*k,t.d*k,(t.tx-r.origin.x)*k+c.x,(t.ty-r.origin.y)*k+c.y};
}
-(AVMutableComposition*)compose:(AVMutableVideoComposition**)outVideo{
    Edit e=self.edit;
    AVMutableComposition *mix=[AVMutableComposition composition];
    CMTime zero=timeAt(0);
    CMTimeRange clip={timeAt(e.a),timeAt(e.b-e.a)};
    if(![mix insertTimeRange:clip ofAsset:self.asset atTime:zero error:0])return nil;
    [mix scaleTimeRange:(CMTimeRange){zero,mix.duration} toDuration:timeAt((e.b-e.a)/e.speed)];
    AVAssetTrack *track=[mix tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if(!track)return nil;
    int w,h;sizeFor(e.aspect,self.w,self.h,&w,&h);
    AVMutableVideoComposition *v=[AVMutableVideoComposition videoComposition];
    v.renderSize=(CGSize){w,h};v.frameDuration=timeAt(1./fmin(60.,self.fps));
    AVMutableVideoCompositionLayerInstruction *layer=[AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:track];
    CGAffineTransform mat=[self matrix:e.a width:w height:h];
    if(!e.moving)[layer setTransform:mat atTime:zero];
    else{
        // Approximate the Blender easing curve by adjacent AVFoundation ramps.
        int n=(int)limit((e.b-e.a)/e.speed*self.fps,1,120);
        for(int i=1;i<=n;i++){
            double t=e.a+(e.b-e.a)*i/n;
            CGAffineTransform next=[self matrix:t width:w height:h];
            long long begin=mix.duration.value*(i-1)/n,end=mix.duration.value*i/n;
            CMTime start=mix.duration,len=mix.duration;
            start.value=begin;len.value=end-begin;
            if(len.value)[layer setTransformRampFromStartTransform:mat toEndTransform:next timeRange:(CMTimeRange){start,len}];
            mat=next;
        }
    }
    AVMutableVideoCompositionInstruction *inst=[AVMutableVideoCompositionInstruction videoCompositionInstruction];
    inst.timeRange=(CMTimeRange){zero,mix.duration};
    inst.layerInstructions=@[layer];v.instructions=@[inst];*outVideo=v;
    return mix;
}
@end
