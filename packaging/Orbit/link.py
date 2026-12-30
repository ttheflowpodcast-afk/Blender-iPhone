"""Generate link-time descriptors for the public iOS APIs used by Orbit."""
import subprocess
from pathlib import Path
out=Path('build/orbit')
libraries={
'/usr/lib/libSystem.B.dylib': '__Unwind_Resume _memcpy _memset _fabs _round _fmax _fmin ___stack_chk_guard ___stack_chk_fail ___memcpy_chk __Block_object_assign __Block_object_dispose __NSConcreteStackBlock __NSConcreteGlobalBlock dyld_stub_binder',
'/usr/lib/libobjc.A.dylib': '_objc_msgSend _objc_getProperty _objc_setProperty_atomic_copy ___objc_personality_v0 _objc_msgSendSuper2 _objc_alloc _objc_alloc_init _objc_retain _objc_release _objc_storeStrong _objc_storeWeak _objc_initWeak _objc_destroyWeak _objc_loadWeakRetained _objc_copyWeak _objc_retainBlock _objc_retainAutorelease _objc_retainAutoreleaseReturnValue _objc_autoreleaseReturnValue _objc_retainAutoreleasedReturnValue _objc_unsafeClaimAutoreleasedReturnValue _objc_autoreleasePoolPush _objc_autoreleasePoolPop __objc_empty_cache',
'Foundation':'___CFConstantStringClassReference NSDictionary NSNumber NSObject NSString NSArray NSMutableArray NSLocale NSThread NSUserDefaults NSURL',
'QuartzCore':'_CACurrentMediaTime',
'AVFoundation':'AVAssetWriter AVAssetWriterInput AVAssetWriterInputPixelBufferAdaptor _AVVideoCodecKey _AVVideoWidthKey _AVVideoHeightKey _AVVideoCodecTypeH264 _AVFileTypeMPEG4 _AVMediaTypeVideo',
'CoreMedia':'_CMTimeMake',
'CoreVideo':'_CVPixelBufferCreate _CVPixelBufferLockBaseAddress _CVPixelBufferUnlockBaseAddress _CVPixelBufferGetBaseAddress _CVPixelBufferGetBytesPerRow _CVBufferRelease',
'CoreGraphics':'_CGColorSpaceCreateDeviceRGB _CGColorSpaceRelease _CGBitmapContextCreate _CGContextDrawImage _CGContextRelease',
'UniformTypeIdentifiers':'UTType',
'ARKit':'ARSession ARWorldTrackingConfiguration',
'UIKit':'_UIAccessibilityIsReduceMotionEnabled _UIAccessibilityIsReduceTransparencyEnabled UIView UIColor UIImage UIImageView UIImageSymbolConfiguration UIFont UILabel UIButton UIApplication UIGlassEffect UIVisualEffectView UISelectionFeedbackGenerator UIImpactFeedbackGenerator UINotificationFeedbackGenerator UITapGestureRecognizer UIPanGestureRecognizer UIPinchGestureRecognizer UIAlertController UIAlertAction UIDocumentPickerViewController UIActivityViewController',
}
args=[]
for i,(name,syms) in enumerate(libraries.items()):
    if not name.startswith('/'):
        name=f'/System/Library/Frameworks/{name}.framework/{name}'
    symbols=[]
    for s in syms.split():
        if s[0].isupper():
            symbols.extend(['_OBJC_CLASS_$_'+s, '_OBJC_METACLASS_$_'+s])
        else:
            symbols.append(s)
    file=out/f'{i}.tbd'
    file.write_text(f"""--- !tapi-tbd
tbd-version: 4
targets: [ arm64-ios ]
install-name: {name}
exports:
  - targets: [ arm64-ios ]
    symbols: [ {', '.join(symbols)} ]
...
""")
    args.append(str(file))
subprocess.run(['ld64.lld','-arch','arm64','-platform_version','ios','26.0','26.0','-dylib','-install_name','@rpath/Orbit.framework/Orbit','-o',str(out/'Orbit'),str(out/'Orbit.o'),*args],check=True)
