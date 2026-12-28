"""Public Apple frameworks referenced by the standalone executable. LLVM LLD 19."""
from pathlib import Path
import subprocess
out=Path('../build/Madar')
system={
 '/usr/lib/libSystem.B.dylib':'_memcpy _memset _memmove _round _floor _fmax _fmin ___stack_chk_guard ___stack_chk_fail __NSConcreteStackBlock __NSConcreteGlobalBlock __Block_object_assign __Block_object_dispose __Unwind_Resume dyld_stub_binder',
 '/usr/lib/libobjc.A.dylib':'_objc_retainAutorelease _objc_getProperty _objc_setProperty_atomic_copy _objc_setProperty_nonatomic_copy _objc_setProperty_nonatomic _objc_msgSend _objc_msgSendSuper2 _objc_alloc _objc_alloc_init _objc_retain _objc_release _objc_storeStrong _objc_retainBlock _objc_autoreleaseReturnValue _objc_retainAutoreleasedReturnValue _objc_unsafeClaimAutoreleasedReturnValue _objc_retainAutoreleaseReturnValue _objc_autoreleasePoolPush _objc_autoreleasePoolPop __objc_empty_cache ___objc_personality_v0',
 'Foundation':'NSObject NSLocale NSString NSMutableArray NSArray NSUserDefaults NSURL NSNumber NSUUID NSBundle NSFileManager NSTimer NSOperationQueue _NSHomeDirectory _NSTemporaryDirectory _NSStringFromClass ___CFConstantStringClassReference',
 'UIKit':'UIResponder UIWindow UIView UIButton UIViewController UIColor UIFont UIImage UIImageView UILabel UIScrollView UIImageSymbolConfiguration UIGlassEffect UIVisualEffectView UIPanGestureRecognizer UIPinchGestureRecognizer UITapGestureRecognizer UIImpactFeedbackGenerator UISelectionFeedbackGenerator UINotificationFeedbackGenerator UIDocumentPickerViewController UIAlertController UIAlertAction UIActivityViewController _UIApplicationMain _UIImagePNGRepresentation _UIImageJPEGRepresentation _UIAccessibilityIsReduceTransparencyEnabled _UIAccessibilityIsReduceMotionEnabled',
 'AVFoundation':'AVMutableComposition AVMutableVideoComposition AVMutableVideoCompositionInstruction AVMutableVideoCompositionLayerInstruction AVAssetExportSession AVURLAsset AVPlayer AVPlayerLayer AVAssetImageGenerator _AVMediaTypeVideo _AVAssetExportPresetHighestQuality _AVFileTypeMPEG4 _AVLayerVideoGravityResizeAspectFill',
 'UniformTypeIdentifiers':'UTType',
 'QuartzCore':'CATransaction _CACurrentMediaTime',
 'CoreMedia':'_CMTimeMakeWithSeconds _CMTimeGetSeconds',
 'CoreGraphics':'_CGRectApplyAffineTransform _CGImageRelease',
}
args=[]
for i,(lib,names) in enumerate(system.items()):
    path=out/f'lib{i}.tbd'
    if not lib.startswith('/'):lib='/System/Library/Frameworks/'+lib+'.framework/'+lib
    symbols=[]
    for s in names.split():
        if s[0].isupper():symbols.extend(['_OBJC_CLASS_$_'+s,'_OBJC_METACLASS_$_'+s])
        else:symbols.append(s)
    path.write_text(f"""--- !tapi-tbd
tbd-version: 4
targets: [ arm64-ios ]
install-name: {lib}
exports:
  - targets: [ arm64-ios ]
    symbols: [ {', '.join(symbols)} ]
...
""")
    args.append(str(path))
subprocess.run(['ld64.lld','-arch','arm64','-platform_version','ios','26.0','26.0','-pie','-o',str(out/'Madar'),*[str(out/(n+'.o')) for n in ('Madar','Shot','Edit')],*args],check=True)
