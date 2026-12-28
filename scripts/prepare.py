"""Apply a narrow, version-checked platform integration on a disposable worktree."""
import json,shutil,subprocess,sys
from pathlib import Path

root=Path(__file__).resolve().parents[1]
vendor=Path(sys.argv[1]).resolve()
def git(*args):
    return subprocess.check_output(['git','-C',str(vendor),*args],text=True).strip()
device=(vendor/'SOURCE_COMMIT.txt').is_file()
if device:
    pins=json.loads((root/'ios/device-source.json').read_text())
    if (vendor/'SOURCE_COMMIT.txt').read_text().strip()!=pins['source']:
        sys.exit('Unexpected device source revision')
    libraries=(vendor/'LIBRARIES.txt').read_text().splitlines()
    for name in ('ios_arm64','macos_arm64'):
        if f"{name} https://projects.blender.org/blender/lib-{name}.git {pins[name]}" not in libraries:
            sys.exit('Library revision does not match source lock')
elif git('rev-parse','HEAD')!='a1de44dd54af75a4c8c4a29a5fed2a1334a87446':
    sys.exit('Unsupported platform source')
elif git('status','--porcelain','--untracked-files=normal','--ignore-submodules=all'):
    sys.exit('Use a clean disposable checkout')

edits={}
def change(file,needle,content):
    p=vendor/file
    s=edits[p] if p in edits else p.read_text()
    if s.count(needle)!=1:
        raise ValueError(file+' layout changed')
    edits[p]=s.replace(needle,content)

ghost='intern/ghost/intern/GHOST_WindowIOS.mm'
change(ghost,'@interface GHOST_IOSViewController : UIViewController',
       'extern "C" void StudioAttach(void *);\n@interface GHOST_IOSViewController : UIViewController')
change(ghost,'  _view.delegate = _renderer;', '''  _view.delegate = _renderer;
  StudioAttach((__bridge void *)self);''')
hook='source/blender/python/intern/bpy_interface.cc'
change(hook,'static _inittab bpy_internal_modules[] = {','''#if defined(WITH_APPLE_CROSSPLATFORM) && !defined(WITH_CROSSCOMPILED_TOOLS)
extern "C" PyObject *PyInit__phone_studio();
#endif
static _inittab bpy_internal_modules[] = {
#if defined(WITH_APPLE_CROSSPLATFORM) && !defined(WITH_CROSSCOMPILED_TOOLS)
    {"_phone_studio", PyInit__phone_studio},
#endif''')
change('source/creator/CMakeLists.txt','target_link_libraries(blender PRIVATE ${LIB})','''target_link_libraries(blender PRIVATE ${LIB})
if(WITH_APPLE_CROSSPLATFORM)
  target_sources(blender PRIVATE "${CMAKE_SOURCE_DIR}/phone/native/Module.cc")
  target_include_directories(blender PRIVATE ${PYTHON_INCLUDE_DIR} ${PYTHON_INCLUDE_DIRS} "${LIBDIR}/python/include/python${PYTHON_VERSION}")
  target_link_libraries(blender PRIVATE "${STUDIO_SWIFT_LIB}" "-framework SwiftUI" "-framework ARKit" "-framework CoreMotion")
  set_target_properties(blender PROPERTIES XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1"
    XCODE_ATTRIBUTE_IPHONEOS_DEPLOYMENT_TARGET "26.0"
    XCODE_ATTRIBUTE_PRODUCT_BUNDLE_IDENTIFIER "org.localstudio.iphone"
    XCODE_ATTRIBUTE_ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES YES)
endif()''')
plist='release/ios/Blender.app/Info.plist'
bundle_id = '${MACOSX_BUNDLE_GUI_IDENTIFIER}' if device else 'org.blenderfoundation.blender'
change(plist,f'<string>{bundle_id}</string>','''<string>org.localstudio.iphone</string>
    <key>NSCameraUsageDescription</key>
    <string>Track the phone for a virtual camera take. No video is saved.</string>
    <key>NSMotionUsageDescription</key>
    <string>Use device rotation to animate the virtual camera.</string>''')
for p,s in edits.items():
    p.write_text(s)
for src,dest in [('studio','scripts/startup/phone_studio'),('native','phone/native')]:
    shutil.copytree(root/src,vendor/dest,ignore=shutil.ignore_patterns('__pycache__'))
print('Patched device source without changing the stable reference')
