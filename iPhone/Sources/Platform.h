#pragma once
#ifdef MADAR_DECLARATIONS
#import "../Build/Public.h"
#else
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <QuartzCore/QuartzCore.h>
#endif
#import "../Core/Edit.h"
#define R CGRectMake
#define T(en,ar) (arabic ? @ar : @en)
#define F(...) [NSString stringWithFormat:__VA_ARGS__]
extern BOOL arabic;
static inline UIColor *rgb(double r,double g,double b,double a){return [UIColor colorWithRed:r/255 green:g/255 blue:b/255 alpha:a];}
static inline UIColor *paper(void){return rgb(248,248,249,1);}
static inline UIColor *secondary(void){return rgb(168,171,181,1);}
static inline UIColor *ink(void){return rgb(10,11,14,1);}
static inline UIColor *amber(void){return rgb(255,163,78,1);}
static inline CMTime timeAt(double seconds){return CMTimeMakeWithSeconds(seconds,60000);}
static inline NSUserDefaults *prefs(void){return NSUserDefaults.standardUserDefaults;}
static inline NSURL *file(NSString *path){return [NSURL fileURLWithPath:path];}
static inline NSString *docs(NSString *key){return [[NSHomeDirectory() stringByAppendingPathComponent:@"Documents"] stringByAppendingPathComponent:key];}
static inline void animate(double d,void(^block)(void)){
    if(UIAccessibilityIsReduceMotionEnabled())block();
    else [UIView animateWithDuration:d delay:0 options:6 animations:block completion:nil];
}
static inline NSString *clockText(double s){
    int x=(int)fmax(0,round(s*100));
    return F(@"%02d:%02d.%02d",x/6000,(x/100)%60,x%100);
}
static inline CGRect box(Box b){return R(b.x,b.y,b.w,b.h);}
static inline NSString *demo(void){return [NSBundle.mainBundle pathForResource:@"Orbit" ofType:@"mp4"];}
static inline NSString *source(NSString *k){return [k isEqualToString:@"demo"]?demo():docs(k);}
static inline NSString *keyFor(NSString *k){return [@"edit." stringByAppendingString:k];}
@interface Shot:NSObject
@property(nonatomic,strong) AVURLAsset *asset;
@property(nonatomic,strong) AVAssetTrack *track;
@property(nonatomic,strong) NSURL *url;
@property double w,h,fps,duration;
@property(nonatomic,copy) NSString *key;
@property(nonatomic) Edit edit;
+(instancetype)open:(NSString*)key;
-(void)save;
-(AVMutableComposition*)compose:(AVMutableVideoComposition**)outVideo;
@end
