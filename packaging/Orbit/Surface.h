// Minimal arm64 public API declarations for cross-compiling without an Apple SDK.
// Apple builds import the SDK headers instead.
typedef signed long NSInteger;
typedef unsigned long NSUInteger;
typedef _Bool BOOL;
typedef double CGFloat;
typedef struct { CGFloat x,y; } CGPoint;
typedef struct { CGFloat width,height; } CGSize;
typedef struct { CGPoint origin; CGSize size; } CGRect;
typedef struct { CGFloat top,left,bottom,right; } UIEdgeInsets;
typedef float v4 __attribute__((ext_vector_type(4)));
typedef struct { v4 columns[4]; } matrix_float4x4;
#define nil ((id)0)
#define YES 1
#define NO 0
#define CGRectMake(a,b,c,d) ((CGRect){{a,b},{c,d}})
#define CGPointMake(a,b) ((CGPoint){a,b})
#define CGAffineTransformMakeScale(a,b) ((CGAffineTransform){a,0,0,b,0,0})
#define CGAffineTransformIdentity CGAffineTransformMakeScale(1,1)
typedef struct {double a,b,c,d,tx,ty;} CGAffineTransform;
@class NSString, NSArray, UIColor, UIImage, UIFont, UIView, UILabel, UIWindow, UIViewController, UIWindowScene, CALayer, UIGestureRecognizer, NSData, NSURL, UIViewController, ARFrame, ARCamera;
__attribute__((objc_root_class)) @interface NSObject
+(id)alloc;
+(id)new;
+(Class)class;
-(id)init;
-(BOOL)isKindOfClass:(Class)c;
@end
@interface NSString:NSObject
+(instancetype)stringWithUTF8String:(const char*)s;
+(instancetype)stringWithFormat:(NSString*)fmt,...;
-(BOOL)isEqualToString:(NSString*)s;
-(BOOL)hasPrefix:(NSString*)s;
-(const char*)UTF8String;
-(double)doubleValue;
-(NSString*)stringByReplacingOccurrencesOfString:(NSString*)a withString:(NSString*)b;
-(NSArray*)componentsSeparatedByString:(NSString*)s;
@end
@interface NSArray:NSObject
+(instancetype)arrayWithObjects:(const id*)values count:(NSUInteger)n;
-(id)objectAtIndexedSubscript:(NSUInteger)n;
-(NSUInteger)count;
-(id)firstObject;
@end
@interface NSMutableArray:NSArray
-(void)addObject:(id)x;
-(void)removeObjectAtIndex:(NSUInteger)n;
-(void)removeAllObjects;
@end
@interface NSLocale:NSObject
+(NSArray*)preferredLanguages;
@end
@interface NSUserDefaults:NSObject
+(instancetype)standardUserDefaults;
-(BOOL)boolForKey:(NSString*)key;
-(void)setBool:(BOOL)b forKey:(NSString*)k;
@end
@interface NSThread:NSObject
+(BOOL)isMainThread;
@end
@interface NSURL:NSObject
+(NSURL*)fileURLWithPath:(NSString*)s;
-(NSString*)path;
@end
@interface UIColor:NSObject
+(instancetype)colorWithRed:(double)r green:(double)g blue:(double)b alpha:(double)a;
+(instancetype)whiteColor;
+(instancetype)clearColor;
@end
@interface UIFont:NSObject
+(UIFont*)systemFontOfSize:(CGFloat)s weight:(CGFloat)w;
+(UIFont*)preferredFontForTextStyle:(NSString*)s;
@end
@interface UIImageSymbolConfiguration:NSObject
+(instancetype)configurationWithPointSize:(CGFloat)size weight:(NSInteger)weight;
@end
#define UIImageSymbolWeightLight 3
@interface UIImage:NSObject
+(instancetype)systemImageNamed:(NSString*)name withConfiguration:(UIImageSymbolConfiguration*)cfg;
+(UIImage*)systemImageNamed:(NSString*)s;
@end
@interface CALayer:NSObject
@property CGFloat cornerRadius;
@property BOOL masksToBounds;
@property CGFloat borderWidth;
@end
@interface UIView:NSObject
-(instancetype)initWithFrame:(CGRect)r;
@property CGRect frame,bounds;
@property CGPoint center;
@property CGFloat alpha;
@property CGAffineTransform transform;
@property BOOL hidden,userInteractionEnabled,clipsToBounds;
@property NSUInteger autoresizingMask;
@property(strong) UIColor *backgroundColor,*tintColor;
@property(copy) NSString *accessibilityLabel,*accessibilityValue;
@property BOOL isAccessibilityElement;
@property(readonly) CALayer *layer;
@property(readonly) UIWindow *window;
@property(readonly) UIEdgeInsets safeAreaInsets;
@property(readonly) UIView *superview;
-(void)addSubview:(UIView*)v;
-(void)removeFromSuperview;
-(void)setNeedsLayout;
-(void)layoutSubviews;
-(void)safeAreaInsetsDidChange;
@property(readonly) NSArray *gestureRecognizers;
-(void)addGestureRecognizer:(UIGestureRecognizer*)g;
+(void)animateWithDuration:(double)t delay:(double)d options:(NSUInteger)o animations:(void(^)(void))a completion:(void(^)(BOOL))c;
@end
@interface UIImageView:UIView
-(instancetype)initWithImage:(UIImage*)image;
@end
@interface UIViewController:NSObject
@property(readonly) UIViewController *presentedViewController;
@property(readonly) UIView *view;
-(void)presentViewController:(UIViewController*)vc animated:(BOOL)b completion:(void(^)(void))c;
@end
@interface UIWindowScene:NSObject
@property(readonly) NSInteger interfaceOrientation;
@end
@interface UIWindow:UIView
@property(readonly) UIViewController *rootViewController;
@property(readonly) UIWindowScene *windowScene;
@end
@interface UIApplication:NSObject
+(instancetype)sharedApplication;
@property(readonly) UIWindow *keyWindow;
@property(readonly) NSArray *windows;
@property(readonly) NSInteger applicationState;
@end
@interface UILabel:UIView
@property(copy) NSString *text;
@property(strong) UIColor *textColor;
@property(strong) UIFont *font;
@property NSInteger textAlignment;
@property BOOL adjustsFontSizeToFitWidth,adjustsFontForContentSizeCategory;
@end
@interface UIControl:UIView
-(void)addTarget:(id)t action:(SEL)a forControlEvents:(NSUInteger)e;
@end
@interface UIButton:UIControl
+(instancetype)buttonWithType:(NSInteger)n;
-(void)setImage:(UIImage*)im forState:(NSUInteger)s;
-(void)setTitle:(NSString*)title forState:(NSUInteger)s;
-(void)setTitleColor:(UIColor*)color forState:(NSUInteger)s;
@property(readonly) UILabel *titleLabel;
@end
@interface UIVisualEffect:NSObject @end
@interface UIBlurEffect:UIVisualEffect
+(instancetype)effectWithStyle:(NSInteger)n;
@end
@interface UIGlassEffect:UIVisualEffect
+(instancetype)effectWithStyle:(NSInteger)n;
@property(strong) UIColor *tintColor;
@end
@interface UIVisualEffectView:UIView
-(instancetype)initWithEffect:(UIVisualEffect*)e;
@property(readonly) UIView *contentView;
@end
@interface UIGestureRecognizer:NSObject
@property BOOL enabled;
-(instancetype)initWithTarget:(id)t action:(SEL)a;
@property(readonly) NSInteger state;
@property(readonly) UIView *view;
-(CGPoint)locationInView:(UIView*)v;
-(void)requireGestureRecognizerToFail:(UIGestureRecognizer*)g;
@end
@interface UITapGestureRecognizer:UIGestureRecognizer
@property NSUInteger numberOfTapsRequired,numberOfTouchesRequired;
@end
@interface UIPanGestureRecognizer:UIGestureRecognizer
@property NSUInteger minimumNumberOfTouches,maximumNumberOfTouches;
-(CGPoint)translationInView:(UIView*)v;
@end
@interface UIPinchGestureRecognizer:UIGestureRecognizer
@property CGFloat scale;
@end
@interface UISelectionFeedbackGenerator:NSObject
-(void)prepare;
-(void)selectionChanged;
@end
@interface UIImpactFeedbackGenerator:NSObject
-(instancetype)initWithStyle:(NSInteger)n;
-(void)impactOccurredWithIntensity:(CGFloat)i;
@end
@interface UINotificationFeedbackGenerator:NSObject
-(void)notificationOccurred:(NSInteger)i;
@end
@interface UIDocumentPickerViewController:UIViewController
-(instancetype)initForOpeningContentTypes:(NSArray*)types asCopy:(BOOL)c;
@property(weak) id delegate;
@end
@protocol UIDocumentPickerDelegate @end
@interface UTType:NSObject
+(instancetype)typeWithIdentifier:(NSString*)s;
@end
@interface UIActivityViewController:UIViewController
-(instancetype)initWithActivityItems:(NSArray*)items applicationActivities:(NSArray*)a;
@end
@interface UITextField:UIView
@property(copy) NSString *text;
@property NSInteger keyboardType;
@end
@interface UIAlertAction:NSObject
+(instancetype)actionWithTitle:(NSString*)t style:(NSInteger)s handler:(void(^)(UIAlertAction*))b;
@end
@interface UIAlertController:UIViewController
+(instancetype)alertControllerWithTitle:(NSString*)t message:(NSString*)m preferredStyle:(NSInteger)s;
-(void)addTextFieldWithConfigurationHandler:(void(^)(UITextField*))b;
@property(readonly) NSArray *textFields;
-(void)addAction:(UIAlertAction*)a;
@end
@interface ARWorldTrackingConfiguration:NSObject
+(BOOL)isSupported;
@end
@interface ARCamera:NSObject
@property(readonly) NSInteger trackingState;
-(matrix_float4x4)viewMatrixForOrientation:(NSInteger)o;
@end
@interface ARFrame:NSObject
@property(readonly) ARCamera *camera;
@property(readonly) double timestamp;
@end
@interface ARSession:NSObject
-(void)runWithConfiguration:(ARWorldTrackingConfiguration*)c;
-(void)pause;
@property(readonly) ARFrame *currentFrame;
@end
extern BOOL UIAccessibilityIsReduceMotionEnabled(void),UIAccessibilityIsReduceTransparencyEnabled(void);
extern double fabs(double),round(double),fmax(double,double),fmin(double,double),CACurrentMediaTime(void);
extern void *memcpy(void*,const void*,unsigned long);
typedef struct {long long value; int timescale; unsigned flags; long long epoch;} CMTime;
typedef void *CVPixelBufferRef;
typedef void *CGContextRef;
typedef void *CGImageRef;
typedef void *CGColorSpaceRef;
extern NSString *const AVVideoCodecKey,*const AVVideoWidthKey,*const AVVideoHeightKey,*const AVVideoCodecTypeH264,*const AVFileTypeMPEG4,*const AVMediaTypeVideo;
extern CMTime CMTimeMake(long long,int);
extern int CVPixelBufferCreate(void*,long,long,unsigned,void*,void**);
extern int CVPixelBufferLockBaseAddress(void*,unsigned long),CVPixelBufferUnlockBaseAddress(void*,unsigned long);
extern void *CVPixelBufferGetBaseAddress(void*);
extern unsigned long CVPixelBufferGetBytesPerRow(void*);
extern void CVBufferRelease(void*);
#define CVPixelBufferRelease CVBufferRelease
extern CGColorSpaceRef CGColorSpaceCreateDeviceRGB(void);
extern void CGColorSpaceRelease(CGColorSpaceRef);
extern CGContextRef CGBitmapContextCreate(void*,unsigned long,unsigned long,unsigned long,unsigned long,CGColorSpaceRef,unsigned);
extern void CGContextDrawImage(CGContextRef,CGRect,CGImageRef);
extern void CGContextRelease(CGContextRef);
@interface UIImage(Studio)
+(instancetype)imageWithContentsOfFile:(NSString*)f;
@property(readonly) CGImageRef CGImage;
@end
@interface NSNumber:NSObject
+(instancetype)numberWithInt:(int)n;
@end
@interface NSDictionary:NSObject
+(instancetype)dictionaryWithObjects:(const id*)values forKeys:(const id*)keys count:(NSUInteger)n;
@end
@interface AVAssetWriterInput:NSObject
+(instancetype)assetWriterInputWithMediaType:(NSString*)type outputSettings:(NSDictionary*)settings;
@property(readonly,getter=isReadyForMoreMediaData) BOOL readyForMoreMediaData;
-(void)markAsFinished;
@end
@interface AVAssetWriter:NSObject
-(instancetype)initWithURL:(NSURL*)url fileType:(NSString*)type error:(void*)err;
-(BOOL)canAddInput:(AVAssetWriterInput*)v;
-(void)addInput:(AVAssetWriterInput*)v;
-(BOOL)startWriting;
-(void)startSessionAtSourceTime:(CMTime)t;
-(void)endSessionAtSourceTime:(CMTime)t;
-(void)finishWritingWithCompletionHandler:(void(^)(void))block;
-(void)cancelWriting;
@property(readonly) NSInteger status;
@end
@interface AVAssetWriterInputPixelBufferAdaptor:NSObject
+(instancetype)assetWriterInputPixelBufferAdaptorWithAssetWriterInput:(AVAssetWriterInput*)i sourcePixelBufferAttributes:(NSDictionary*)settings;
-(BOOL)appendPixelBuffer:(CVPixelBufferRef)buffer withPresentationTime:(CMTime)t;
@end
