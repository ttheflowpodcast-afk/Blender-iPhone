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
#define nil ((id)0)
#define YES 1
#define NO 0
#define CGRectMake(a,b,c,d) ((CGRect){{a,b},{c,d}})
#define CGPointMake(a,b) ((CGPoint){a,b})
#define CGAffineTransformMakeScale(a,b) ((CGAffineTransform){a,0,0,b,0,0})
#define CGAffineTransformIdentity CGAffineTransformMakeScale(1,1)
typedef struct {double a,b,c,d,tx,ty;} CGAffineTransform;
@class NSString, NSArray, UIColor, UIImage, UIFont, UIView, UILabel, UIWindow, UIViewController, UIWindowScene, CALayer, UIGestureRecognizer, NSData, NSURL, UIViewController;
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
@interface UIImage:NSObject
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
-(void)addGestureRecognizer:(UIGestureRecognizer*)g;
+(void)animateWithDuration:(double)t delay:(double)d options:(NSUInteger)o animations:(void(^)(void))a completion:(void(^)(BOOL))c;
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
@property(strong) UIViewController *rootViewController;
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
typedef struct {long long value; int timescale; unsigned flags; long long epoch;} CMTime;
typedef struct { CMTime start,duration; } CMTimeRange;
typedef void *CGImageRef;
extern BOOL UIAccessibilityIsReduceMotionEnabled(void),UIAccessibilityIsReduceTransparencyEnabled(void);
extern double fabs(double),round(double),floor(double),fmax(double,double),fmin(double,double),CACurrentMediaTime(void);
extern NSString *NSStringFromClass(Class),*NSHomeDirectory(void),*NSTemporaryDirectory(void);
extern int UIApplicationMain(int,char **,NSString*,NSString*);
@protocol UIApplicationDelegate @end
@protocol UIWindowSceneDelegate @end
@interface UIResponder:NSObject @end
@interface UIScene:NSObject @end
@interface UISceneSession:NSObject @end
@interface UISceneConnectionOptions:NSObject @end
@interface UIWindow(Madar)
-(instancetype)initWithWindowScene:(UIWindowScene*)scene;
-(void)makeKeyAndVisible;
@end
@interface UIView(Extra)
@property NSInteger contentMode;
@property NSInteger overrideUserInterfaceStyle;
@property(readonly) NSArray *subviews;
-(void)layoutIfNeeded;
@end
@interface UIViewController(Extra)
-(void)viewDidLoad;
-(void)viewDidAppear:(BOOL)animated;
-(void)viewDidDisappear:(BOOL)animated;
-(void)viewDidLayoutSubviews;
-(void)viewSafeAreaInsetsDidChange;
-(void)dismissViewControllerAnimated:(BOOL)animated completion:(void(^)(void))b;
@end
@interface NSString(Extra)
@property(readonly) NSUInteger length;
@property(readonly) NSString *lastPathComponent,*stringByDeletingPathExtension,*pathExtension,*lowercaseString;
-(NSString*)stringByAppendingPathComponent:(NSString*)component;
-(NSString*)stringByAppendingString:(NSString*)s;
@end
@interface NSNumber:NSObject
+(instancetype)numberWithInt:(int)x;
+(instancetype)numberWithDouble:(double)x;
@property(readonly) double doubleValue;
@property(readonly) int intValue;
@end
@interface NSDictionary:NSObject
+(instancetype)dictionaryWithObjects:(const id*)a forKeys:(const id*)keys count:(NSUInteger)n;
-(id)objectForKeyedSubscript:(id)k;
@end
@interface NSUserDefaults(Store)
-(id)objectForKey:(NSString*)k;
-(void)setObject:(id)obj forKey:(NSString*)k;
-(void)removeObjectForKey:(NSString*)k;
@end
@interface NSMutableArray(Store)
+(instancetype)arrayWithArray:(NSArray*)a;
-(void)insertObject:(id)x atIndex:(NSUInteger)i;
-(void)removeObject:(id)x;
-(void)removeLastObject;
@property(readonly) id lastObject;
@end
@interface NSUUID:NSObject
+(instancetype)UUID;
@property(readonly) NSString *UUIDString;
@end
@interface NSBundle:NSObject
+(instancetype)mainBundle;
-(NSString*)pathForResource:(NSString*)r ofType:(NSString*)ext;
@end
@interface NSFileManager:NSObject
+(instancetype)defaultManager;
-(BOOL)copyItemAtURL:(NSURL*)src toURL:(NSURL*)dst error:(id*)error;
-(BOOL)removeItemAtURL:(NSURL*)url error:(id*)error;
-(BOOL)fileExistsAtPath:(NSString*)s;
@end
@interface NSTimer:NSObject
+(instancetype)scheduledTimerWithTimeInterval:(double)dt target:(id)t selector:(SEL)s userInfo:(id)obj repeats:(BOOL)r;
-(void)invalidate;
@end
@interface NSOperationQueue:NSObject
+(instancetype)mainQueue;
@property NSInteger maxConcurrentOperationCount;
-(void)addOperationWithBlock:(void(^)(void))b;
-(void)cancelAllOperations;
@end
@interface UIScrollView:UIView
@property CGSize contentSize;
@property CGPoint contentOffset;
@property BOOL showsVerticalScrollIndicator;
@end
@interface UIImage(Extra)
+(instancetype)imageNamed:(NSString*)s;
+(instancetype)imageWithCGImage:(CGImageRef)g;
+(instancetype)imageWithContentsOfFile:(NSString*)s;
@end
@interface UIImageView:UIView
@property(strong) UIImage *image;
@end
@interface CALayer(Extra)
-(void)addSublayer:(CALayer*)l;
-(void)removeFromSuperlayer;
@property CGRect frame;
@end
@interface CATransaction:NSObject
+(void)begin;
+(void)setDisableActions:(BOOL)v;
+(void)commit;
@end
@interface UILongPressGestureRecognizer:UIGestureRecognizer @end
@interface AVAssetTrack:NSObject
@property(readonly) CGSize naturalSize;
@property(readonly) CGAffineTransform preferredTransform;
@property(readonly) float nominalFrameRate;
@end
@interface AVAsset:NSObject
@property(readonly) CMTime duration;
-(NSArray*)tracksWithMediaType:(NSString*)type;
@end
@interface AVURLAsset:AVAsset
+(instancetype)URLAssetWithURL:(NSURL*)url options:(NSDictionary*)opts;
@end
@interface AVAssetImageGenerator:NSObject
+(instancetype)assetImageGeneratorWithAsset:(AVAsset*)a;
@property BOOL appliesPreferredTrackTransform;
@property CGSize maximumSize;
-(CGImageRef)copyCGImageAtTime:(CMTime)t actualTime:(CMTime*)a error:(id*)err;
@end
@interface AVPlayer:NSObject
+(instancetype)playerWithURL:(NSURL*)url;
@property float rate;
@property BOOL muted;
-(void)pause;
-(CMTime)currentTime;
-(void)seekToTime:(CMTime)t toleranceBefore:(CMTime)b toleranceAfter:(CMTime)a;
-(void)playImmediatelyAtRate:(float)x;
@end
@interface AVPlayerLayer:CALayer
+(instancetype)playerLayerWithPlayer:(AVPlayer*)p;
@property(copy) NSString *videoGravity;
@end
@interface AVMutableComposition:AVAsset
+(instancetype)composition;
-(BOOL)insertTimeRange:(CMTimeRange)range ofAsset:(AVAsset*)a atTime:(CMTime)t error:(id*)err;
-(void)scaleTimeRange:(CMTimeRange)range toDuration:(CMTime)d;
@end
@interface AVMutableVideoCompositionLayerInstruction:NSObject
+(instancetype)videoCompositionLayerInstructionWithAssetTrack:(AVAssetTrack*)t;
-(void)setTransform:(CGAffineTransform)t atTime:(CMTime)time;
@end
@interface AVMutableVideoCompositionInstruction:NSObject
+(instancetype)videoCompositionInstruction;
@property CMTimeRange timeRange;
@property(copy) NSArray *layerInstructions;
@end
@interface AVMutableVideoComposition:NSObject
+(instancetype)videoComposition;
@property CGSize renderSize;
@property CMTime frameDuration;
@property(copy) NSArray *instructions;
@end
@interface AVAssetExportSession:NSObject
-(instancetype)initWithAsset:(AVAsset*)a presetName:(NSString*)s;
@property(strong) AVMutableVideoComposition *videoComposition;
@property(copy) NSString *outputFileType;
@property(copy) NSURL *outputURL;
@property(readonly) NSInteger status;
@property(readonly) float progress;
-(void)exportAsynchronouslyWithCompletionHandler:(void(^)(void))handler;
-(void)cancelExport;
@end
extern NSString *const AVMediaTypeVideo,*const AVAssetExportPresetHighestQuality,*const AVFileTypeMPEG4,*const AVLayerVideoGravityResizeAspectFill;
extern CMTime CMTimeMakeWithSeconds(double,int);
extern double CMTimeGetSeconds(CMTime);
extern CGRect CGRectApplyAffineTransform(CGRect,CGAffineTransform);
extern void CGImageRelease(CGImageRef);
@interface AVMutableVideoCompositionLayerInstruction(Extra)
-(void)setTransformRampFromStartTransform:(CGAffineTransform)a toEndTransform:(CGAffineTransform)b timeRange:(CMTimeRange)range;
@end
@interface AVAssetImageGenerator(Extra)
@property(strong) AVMutableVideoComposition *videoComposition;
@property CMTime requestedTimeToleranceBefore,requestedTimeToleranceAfter;
@end
@interface NSData:NSObject
-(BOOL)writeToFile:(NSString*)path atomically:(BOOL)atomic;
@end
extern NSData *UIImagePNGRepresentation(UIImage*img);
extern NSData *UIImageJPEGRepresentation(UIImage*img,double quality);
@interface UIButton(Extra)
@property BOOL enabled;
@property(readonly) UIImageView *imageView;
@end
@interface UIImageSymbolConfiguration:NSObject
+(instancetype)configurationWithPointSize:(double)s weight:(NSInteger)w;
@end
@interface UIImage(Symbols)
+(instancetype)systemImageNamed:(NSString*)s withConfiguration:(UIImageSymbolConfiguration*)c;
@end
@interface UIGestureRecognizer(Extra)
@property BOOL enabled;
@end
@interface UILabel(Extra)
@property NSInteger numberOfLines;
@end
@interface UIColor(Extra)
@property(readonly) void *CGColor;
@end
@interface CALayer(Extra2)
@property void *borderColor;
@end
@interface NSString(Format)
-(NSString*)stringByAppendingPathExtension:(NSString*)s;
@end
@interface UIView(Extra2)
@property NSInteger tag;
@end
@class NSError;
@interface UIActivityViewController(Extra)
@property(copy) void (^completionWithItemsHandler)(NSString*,BOOL,NSArray*,NSError*);
@end
