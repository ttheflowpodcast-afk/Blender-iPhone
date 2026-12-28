"""Assemble an unsigned iPhone app exclusively from this target's outputs."""
from pathlib import Path
import hashlib,plistlib,struct,zipfile
base=Path(__file__).resolve().parents[1]
binary=(base/'../build/Madar/Madar').read_bytes()
dest=base/'../dist/Madar-1.0.1-preview.ipa'
dest.parent.mkdir(exist_ok=True)
bundle='Payload/Madar.app/'
meta=dict(CFBundleIdentifier='studio.madar.iphone.shots',CFBundleName='Madar',
          CFBundleDisplayName='Madar',CFBundleShortVersionString='1.0.1',CFBundleVersion='2',
          CFBundleExecutable='Madar',CFBundlePackageType='APPL',CFBundleInfoDictionaryVersion='6.0',
          UIDeviceFamily=[1],MinimumOSVersion='26.0',CFBundleSupportedPlatforms=['iPhoneOS'],
          CFBundleLocalizations=['ar','en'],CFBundleDevelopmentRegion='en',
          CFBundleIcons=dict(CFBundlePrimaryIcon=dict(CFBundleIconFiles=['Icon60'])),
          CFBundleIconFiles=['Icon60'],LSRequiresIPhoneOS=True,
          UILaunchScreen={},UIUserInterfaceStyle='Dark',UIStatusBarStyle='UIStatusBarStyleLightContent',
          NSPhotoLibraryAddUsageDescription='Save a video or still when you choose Save from the share sheet.',
          UISupportedInterfaceOrientations=['UIInterfaceOrientation'+s for s in ('Portrait','LandscapeLeft','LandscapeRight')],
          UIApplicationSceneManifest=dict(UIApplicationSupportsMultipleScenes=False,
               UISceneConfigurations={'UIWindowSceneSessionRoleApplication':[
                    dict(UISceneConfigurationName='Madar',UISceneDelegateClassName='MadarScene')]}))
files=['Icon60@2x.png','Icon60@3x.png','Mark.png','Solar.jpg','Orbit.mp4','BSD.txt']
with zipfile.ZipFile(dest,'w') as z:
    def write(name,data,mode=0o100644):
        item=zipfile.ZipInfo(bundle+name)
        item.external_attr=mode<<16
        z.writestr(item,data,compress_type=zipfile.ZIP_DEFLATED)
    write('Info.plist',plistlib.dumps(meta,fmt=plistlib.FMT_BINARY))
    write('Madar',binary,0o100755)
    for name in files:write(name,(base/'Resources'/name).read_bytes())
    write('ar.lproj/InfoPlist.strings',plistlib.dumps(dict(CFBundleDisplayName='مدار'),fmt=plistlib.FMT_BINARY))
with zipfile.ZipFile(dest) as z:
    assert z.testzip() is None and len(z.namelist())==len(files)+3
    info=plistlib.loads(z.read(bundle+'Info.plist'))
    exe=bundle+info['CFBundleExecutable']
    assert z.getinfo(exe).external_attr>>16 & 0o111
    m=z.read(exe)
    assert all(b in m for b in (b'MadarApp',b'MadarScene',b'MadarViewController',b'_UIApplicationMain'))
    assert all(b not in m for b in (b'GHOST_Window',b'Orbit.framework',b'PyInit_',b'_CTypes'))
    magic,cpu,_,kind,n,*_=struct.unpack_from('<8I',m)
    assert (magic,cpu,kind)==(0xfeedfacf,0x0100000c,2)
    pos=32;versions=[];main=False
    for i in range(n):
        cmd,size=struct.unpack_from('<II',m,pos)
        assert size>=8 and pos+size<=len(m)
        if cmd==0x32:versions.append(struct.unpack_from('<II',m,pos+8))
        if cmd==0x80000028:main=True
        pos+=size
    assert main and versions==[(2,26<<16)]
    assert z.read(bundle+'Orbit.mp4')[4:8]==b'ftyp'
digest=hashlib.sha256(dest.read_bytes()).hexdigest()
dest.with_suffix('.sha256').write_text(digest+'  '+dest.name+'\n')
print(dest,digest)
