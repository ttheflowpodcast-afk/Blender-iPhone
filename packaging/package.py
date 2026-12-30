"""Run from repo root. Repackage licensed resources for personal testing only."""
import struct,hashlib, plistlib, shutil, sys, zipfile
from pathlib import Path
sys.path.insert(0, str(Path.cwd()/'scripts'))
from verify_ipa import device

src, out = map(Path, sys.argv[1:])
def sha(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f,'sha256').hexdigest()
assert sha(src)=='36469a66ba37fb8197c60ddd77881844c1092cf72b5d253d4ceb0d54a48340e6'
base='Payload/Blender.app/'
startup=base+'Assets/5.2/scripts/startup/phone_studio/'
files={'__init__.py':'packaging/startup.py','panel.py':'packaging/panel.py',
       'actions.py':'studio/actions.py','motion.py':'studio/motion.py',
       'viewport.py':'packaging/viewport.py','movie.py':'packaging/movie.py'}
framework=base+'Frameworks/Orbit.framework/'
native=Path('build/orbit/Orbit').read_bytes()
def check_framework(data):
    magic,cpu,_,kind,count,_,_,_=struct.unpack_from('<8I',data)
    assert (magic,cpu,kind)==(0xfeedfacf,0x0100000c,6)
    pos=32
    versions=[]
    for _ in range(count):
        cmd,size=struct.unpack_from('<II',data,pos)
        assert size>=8 and pos+size<=len(data)
        if cmd==0x32:versions.append(struct.unpack_from('<II',data,pos+8))
        pos+=size
    assert versions==[(2,26<<16)]
    assert all(('_orbit_'+x).encode() in data for x in ['start','state','next','share','pose','note','end'])
check_framework(native)

with zipfile.ZipFile(src) as z, zipfile.ZipFile(out,'x',compression=8,compresslevel=5) as dest:
    for item in z.infolist():
        name=item.filename
        if name.startswith(base+'_CodeSignature/') or name==base+'AppIcon60x60@2x.png':
            continue
        if name==base+'Info.plist':
            p=plistlib.loads(z.read(name))
            p.update(CFBundleIdentifier='org.localstudio.phonepanel',CFBundleDisplayName='Studio Orbit',CFBundleVersion='522',
                     CFBundleShortVersionString='5.2.2',UIDeviceFamily=[1],
                     NSCameraUsageDescription='Track your iPhone to animate a virtual camera. Camera images are not saved.',
                     NSMotionUsageDescription='Use device orientation to animate the scene camera.',
                     CFBundleIcons={'CFBundlePrimaryIcon':{'CFBundleIconFiles':['Orbit60']}},
                     CFBundleIconFiles=['Orbit60'])
            dest.writestr(item,plistlib.dumps(p,fmt=plistlib.FMT_BINARY))
        else:
            with z.open(name) as f, dest.open(item,'w') as g:
                shutil.copyfileobj(f,g,1024**2)
    for factor in (2,3):
        dest.writestr(base+f'Orbit60@{factor}x.png',Path(f'packaging/Orbit/icon{60*factor}.png').read_bytes())
    dest.writestr(framework+'Info.plist',Path('packaging/Orbit/Info.plist').read_bytes())
    binary=zipfile.ZipInfo(framework+'Orbit')
    binary.external_attr=0o100755<<16
    dest.writestr(binary,native)
    for name,path in files.items():
        dest.writestr(startup+name,Path(path).read_bytes())
    dest.writestr(base+'Studio-GPL.txt',Path('docs/GPL-3.0.txt').read_bytes())
    dest.writestr(base+'Studio-notice.txt',Path('packaging/README.md').read_bytes())
with zipfile.ZipFile(out) as z, zipfile.ZipFile(src) as original:
    assert z.testzip() is None and len(set(z.namelist()))==len(z.namelist())
    info=plistlib.loads(z.read(base+'Info.plist'))
    assert info['CFBundleIdentifier']=='org.localstudio.phonepanel'
    assert info['MinimumOSVersion']=='26.0' and info['UIDeviceFamily']==[1]
    assert z.read(framework+'Orbit')==native
    assert info['UIFileSharingEnabled'] and 'blend' in info['CFBundleDocumentTypes'][0]['CFBundleTypeExtensions']
    assert all('UIInterfaceOrientation'+x in info['UISupportedInterfaceOrientations'] for x in ('Portrait','LandscapeLeft','LandscapeRight'))
    assert z.getinfo(framework+'Orbit').external_attr>>16 & 0o111
    assert plistlib.loads(z.read(framework+'Info.plist'))['CFBundleExecutable']=='Orbit'
    assert info['NSCameraUsageDescription'] and info['NSMotionUsageDescription']
    assert info['CFBundleShortVersionString']=='5.2.2' and info['CFBundleExecutable']=='Blender'
    exe=base+'Blender'
    assert z.getinfo(exe).external_attr>>16 & 0o111
    with z.open(exe) as f:
        device(f)
    with z.open(exe) as f, original.open(exe) as g:
        assert hashlib.file_digest(f,'sha256').digest()==hashlib.file_digest(g,'sha256').digest()
    for name,path in files.items():
        assert z.read(startup+name)==Path(path).read_bytes()
    for name in ['scripts/startup/bl_ui/__init__.py','datafiles/startup.blend','python/lib/python3.11/encodings/__init__.py']:
        assert z.getinfo(base+'Assets/5.2/'+name).file_size
print(sha(out),out.name)
