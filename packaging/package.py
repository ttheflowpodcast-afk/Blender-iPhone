"""Run from repo root. Repackage licensed resources for personal testing only."""
import hashlib, plistlib, shutil, sys, zipfile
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
files={'__init__.py':'packaging/panel.py','actions.py':'studio/actions.py'}
with zipfile.ZipFile(src) as z, zipfile.ZipFile(out,'x',compression=8,compresslevel=5) as dest:
    for item in z.infolist():
        name=item.filename
        if name.startswith(base+'_CodeSignature/'):
            continue
        if name==base+'Info.plist':
            p=plistlib.loads(z.read(name))
            p.update(CFBundleIdentifier='org.localstudio.phonepanel',CFBundleDisplayName='Studio 5.2')
            dest.writestr(item,plistlib.dumps(p,fmt=plistlib.FMT_BINARY))
        else:
            with z.open(name) as f, dest.open(item,'w') as g:
                shutil.copyfileobj(f,g,1024**2)
    for name,path in files.items():
        dest.writestr(startup+name,Path(path).read_bytes())
    dest.writestr(base+'Studio-GPL.txt',Path('docs/GPL-3.0.txt').read_bytes())
    dest.writestr(base+'Studio-notice.txt',Path('packaging/README.md').read_bytes())
with zipfile.ZipFile(out) as z, zipfile.ZipFile(src) as original:
    assert z.testzip() is None and len(set(z.namelist()))==len(z.namelist())
    info=plistlib.loads(z.read(base+'Info.plist'))
    assert info['CFBundleIdentifier']=='org.localstudio.phonepanel'
    assert info['MinimumOSVersion']=='26.0' and 1 in info['UIDeviceFamily']
    assert info['CFBundleShortVersionString']=='5.2.0' and info['CFBundleExecutable']=='Blender'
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
