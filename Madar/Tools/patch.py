"""One-way Madar integration, only inside a verified, disposable source copy."""
from pathlib import Path
import hashlib, json, plistlib, shutil, sys

here=Path(__file__).resolve().parents[1]
repo=here.parent
vendor=Path(sys.argv[1]).resolve()
lock=json.loads((here/'Engine.lock.json').read_text())
if (vendor/'SOURCE_COMMIT.txt').read_text().strip()!=lock['source']:
    sys.exit("Incorrect engine source")
recipes=vendor/'build_files/build_environment/cmake/versions.cmake'
if hashlib.sha256(recipes.read_bytes()).hexdigest()!=lock['versions_sha256']:
    sys.exit('Unexpected build dependency recipes')
for platform in ('macos_arm64','ios_arm64'):
    if f"{platform} https://projects.blender.org/blender/lib-{platform}.git {lock[platform]}" not in (vendor/'LIBRARIES.txt').read_text().splitlines():
        sys.exit("Invalid library lock")
if (vendor/'madar-native').exists():
    sys.exit("Already patched. Refresh only the disposable source tree.")
app=vendor/'release/ios/Blender.app'
patches={}
def change(relative,before,after):
    p=vendor/relative
    old=patches.get(p,p.read_text())
    if old.count(before)!=1:
        raise ValueError("Patch context mismatch in "+relative)
    patches[p]=old.replace(before,after)

ghost='intern/ghost/intern/GHOST_WindowIOS.mm'
hook='source/blender/python/intern/bpy_interface.cc'
creator='source/creator/CMakeLists.txt'
change(ghost,'@interface GHOST_IOSViewController : UIViewController',
       'extern "C" void MadarAttach(void *);\n@interface GHOST_IOSViewController : UIViewController')
change(ghost,'  [ghost_rootWindow registerGestureRecognizers];','''  if (full_screen_) {
    MadarAttach((__bridge void *)m_uiview_controller);
  } else {
    [ghost_rootWindow registerGestureRecognizers];
  }''')
change(hook,'static _inittab bpy_internal_modules[] = {','''#if defined(WITH_APPLE_CROSSPLATFORM) && !defined(WITH_CROSSCOMPILED_TOOLS)
extern "C" PyObject *PyInit__phone_studio();
#endif
static _inittab bpy_internal_modules[] = {
#if defined(WITH_APPLE_CROSSPLATFORM) && !defined(WITH_CROSSCOMPILED_TOOLS)
    {"_phone_studio", PyInit__phone_studio},
#endif''')
change(creator,'target_link_libraries(blender PRIVATE ${LIB})','''target_link_libraries(blender PRIVATE ${LIB})
if(WITH_APPLE_CROSSPLATFORM)
  include("${CMAKE_SOURCE_DIR}/madar-native/Madar.cmake")
endif()''')
plist=plistlib.loads((app/'Info.plist').read_bytes())
plist.update(CFBundleName='Madar',CFBundleDisplayName='Madar',CFBundleIdentifier='org.madar.editor',
             CFBundleShortVersionString='2.0.2',CFBundleVersion='202',
             NSCameraUsageDescription='Track your iPhone to position a virtual camera. No camera images are saved.',
             NSLocalNetworkUsageDescription='Connect to your paired computer or a server you choose.',
             NSMicrophoneUsageDescription='Transcribe a voice command locally while you hold the microphone.',
             NSMotionUsageDescription='Use device orientation to aim your scene camera.',
             UIStatusBarHidden=False,UILaunchStoryboardName='Main',
             UISupportsDocumentBrowser=False,LSSupportsOpeningDocumentsInPlace=False,
             UIFileSharingEnabled=True,CFBundleDevelopmentRegion='en',CFBundleLocalizations=['en','ar'])
# Only import explicit copies through our file picker.
plist.pop('CFBundleDocumentTypes',None)
plist['UTImportedTypeDeclarations']=plist.pop('UTExportedTypeDeclarations',[])
for decl in plist['UTImportedTypeDeclarations']:
    decl.pop('UTTypeIcons',None)
plist.pop('com.apple.developer.kernel.increased-memory-limit',None)
icons=app/'Assets.xcassets/AppIcon.appiconset'
icon=json.loads((icons/'Contents.json').read_text())['images'][0]['filename']
assert Path(icon).name==icon and (icons/icon).is_file()
target=vendor/'scripts/startup/madar'
if target.exists():
    raise ValueError("Unexpected startup module")
shutil.copytree(here/'Engine',target,ignore=shutil.ignore_patterns('__pycache__','*.pyc'))
native=vendor/'madar-native'
native.mkdir()
for filename in ['Module.cc','Queue.cc','Studio.h']:
    shutil.copy2(repo/'native'/filename,native)
shutil.copy2(here/'Tools/Madar.cmake',native)
shutil.copytree(here/'App',native/'App')
shutil.copytree(here/'Resources',native/'Resources')
shutil.copy2(here/'Resources/Madar.png',icons/icon)
for p,s in patches.items():
    p.write_text(s)
(app/'Info.plist').write_bytes(plistlib.dumps(plist))
print("MADAR_PATCH_PASS",lock['source'])
