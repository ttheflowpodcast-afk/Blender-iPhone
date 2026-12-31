"""Assemble the unsigned Madar app from the pinned community engine and Xcode output."""
import hashlib
import json
from pathlib import Path
import plistlib
import shutil
import struct
import subprocess
import sys
import zipfile
from stage import files
sys.path.insert(0,str(Path('Madar/Tools').resolve()))
from audit import audit,check

OLD='@rpath/libOpenImageDenoise.dylib'
KIT='Frameworks/MadarKit.framework/MadarKit'
LINK='@executable_path/'+KIT
BASE='Payload/Madar.app/'
ORIGIN='Payload/Blender.app/'
START='Assets/5.2/scripts/startup/madar/'
KIT_ID='org.madar.editor.MadarKit'
VERSION='2.0.3'
BUILD='203'
LLAMA='Frameworks/llama.framework/llama'
LLAMA_SHA='e5350401f542a881ede8287559f0d6e97f85e8b255fc0c69a445d5aa7dba8301'

def commands(data,kind):
    magic,cpu,_,filetype,count,total,_,_=struct.unpack_from('<8I',data)
    check((magic,cpu,filetype)==(0xfeedfacf,0x100000c,kind),'arm64 Mach-O type')
    cursor=32
    platform=[]
    libs=[]
    for _ in range(count):
        cmd,length=struct.unpack_from('<II',data,cursor)
        check(length>=8 and cursor+length<=32+total,'malformed load commands')
        if cmd in (0xc,0x80000018,0x8000001f):
            off=struct.unpack_from('<I',data,cursor+8)[0]
            libs.append(data[cursor+off:cursor+length].split(b'\0')[0].decode())
        elif cmd==0x32:
            platform.append(struct.unpack_from('<I',data,cursor+8)[0])
        cursor+=length
    check(platform==[2] and cursor==32+total,'iOS platform')
    return libs

def digest(path):
    h=hashlib.sha256()
    with path.open('rb') as f:
        for data in iter(lambda:f.read(1024*1024),b''):
            h.update(data)
    return h.hexdigest()

def link(engine,kit):
    before=commands(engine.read_bytes(),2)
    check(before.count(OLD)==1,'unexpected engine imports')
    symbols=subprocess.check_output(['xcrun','nm','-uj',str(engine)],text=True)
    required={name for name in symbols.splitlines() if name.startswith('_oidn')}
    exported=set((kit/'exports').read_text().splitlines())
    check('_oidnGetNumPhysicalDevices' in required,'missing device check')
    check(not (required-exported),f'missing imports {required-exported}')
    subprocess.run(['xcrun','install_name_tool','-change',OLD,LINK,str(engine)],check=True)
    actual=commands(engine.read_bytes(),2)
    check(actual==[LINK if s==OLD else s for s in before],'engine linkage')
    print('MADAR_LINK_PASS',len(required),'retired filter imports, optional Apple Core ML')

def payload(info,icon):
    info.update(CFBundleIdentifier='org.madar.editor',CFBundleDisplayName='Madar',
                CFBundleName='Madar',CFBundleShortVersionString=VERSION,CFBundleVersion=BUILD,
                UIDeviceFamily=[1],CFBundleLocalizations=['en','ar'],CFBundleDevelopmentRegion='en',
                UISupportsDocumentBrowser=False,LSSupportsOpeningDocumentsInPlace=False,
                UIStatusBarHidden=False,UIFileSharingEnabled=True,
                NSCameraUsageDescription='Track your phone to move the virtual camera. No camera images are saved.',
                NSLocalNetworkUsageDescription='Connect to your paired computer or a server you choose.',
             NSMicrophoneUsageDescription='Transcribe a voice command locally while you hold the microphone.',
             NSMotionUsageDescription='Use device orientation to aim your scene camera.')
    for key in ['CFBundleDocumentTypes','CFBundleIconName','CFBundleIcons','CFBundleIcons~ipad',
                'CFBundleIconFiles','com.apple.developer.kernel.increased-memory-limit']:
        info.pop(key,None)
    info['UTImportedTypeDeclarations']=info.pop('UTExportedTypeDeclarations',[])
    for item in info['UTImportedTypeDeclarations']:
        item.pop('UTTypeIcons',None)
    info.update(icon)
    return plistlib.dumps(info,fmt=plistlib.FMT_BINARY)

def verify(path):
    audit(path)
    with zipfile.ZipFile(path) as z:
        p=plistlib.loads(z.read(BASE+'Info.plist'))
        check(p['CFBundleVersion']==BUILD and p['CFBundleShortVersionString']==VERSION,'versions')
        check(p.get('NSMicrophoneUsageDescription') and p.get('NSLocalNetworkUsageDescription'),'local permissions')
        check(p.get('NSMotionUsageDescription') and p.get('NSCameraUsageDescription'),'permissions')
        check(p['CFBundleExecutable']=='Blender' and p['UIFileSharingEnabled'],'engine')
        check(p['CFBundleIcons']['CFBundlePrimaryIcon']['CFBundleIconName']=='AppIcon','icon')
        check(z.getinfo(BASE+'Assets.car').file_size>1000,'asset catalog')
        for f in ['Blender',KIT]:
            check(z.getinfo(BASE+f).external_attr>>16 & 0o111,'not executable')
        with z.open(BASE+'Blender') as f:
            deps=commands(f.read(65536),2)
        check(LINK in deps and OLD not in deps,'native integration')
        requirements=set(deps)
        code=z.read(BASE+KIT)
        check('@rpath/llama.framework/llama' in commands(code,6),'Qwen dependency')
        check(b'_madar_qwen' in code and b'WhisperKit' in code,'native inference')
        llama=z.read(BASE+LLAMA)
        check(hashlib.sha256(llama).hexdigest()==LLAMA_SHA,'llama SHA')
        check(all(d.startswith(('/usr/lib/','/System/Library/')) for d in commands(llama,6)),'unexpected llama dependency')
        check(plistlib.loads(z.read(BASE+'Frameworks/llama.framework/Info.plist'))['CFBundleExecutable']=='llama','llama identity')
        for sym in ('_MadarAttach','_madar_install','_madar_next','_madar_finish','_studio_send','_studio_read'):
            check(sym.encode() in code,sym)
        for name in z.namelist():
            if name.endswith('.dylib') or name==BASE+KIT:
                with z.open(name) as f:
                    deps=commands(f.read(65536),6)
                requirements.update(deps)
                check(not any('openimagedenoise' in d.lower() for d in deps),name)
                if name==BASE+KIT:
                    check(any('CoreML.framework' in d for d in deps),'Core ML system framework')
        for dep in requirements:
            if dep=='@rpath/llama.framework/llama':continue
            if dep.startswith('@rpath/') and not dep.startswith('@rpath/libswift'):
                check(BASE+'Assets/lib/'+dep.split('/',1)[1] in z.namelist(),dep)
        for name,data in files():
            check(z.read(BASE+START+name)==data,name)
        for item in ('Kora.blend','Kora.png','Models.json','Workflows.json','RuntimeModels.json','PrivacyInfo.xcprivacy'):
            check(z.read(BASE+item)==(Path('Madar/Resources')/item).read_bytes(),item)
        check(plistlib.loads(z.read(BASE+'Frameworks/MadarKit.framework/Info.plist'))['CFBundleIdentifier']==KIT_ID,'framework identity')
    print('MADAR_KIT_IPA_PASS',digest(path),path.stat().st_size)

def build(src,out):
    pins=json.loads(Path('Madar/Kit/Engine.json').read_text())
    check(digest(src)==pins['sha256'],'unverified upstream archive')
    kit=Path('build/kit')
    assets=kit/'assets'
    icon=plistlib.loads((kit/'icon.plist').read_bytes())
    engine=kit/'Blender'
    binary=kit/'MadarKit.framework/MadarKit'
    kitinfo=dict(CFBundleIdentifier=KIT_ID,CFBundleName='MadarKit',CFBundleExecutable='MadarKit',
                 CFBundleDevelopmentRegion='en',CFBundlePackageType='FMWK',CFBundleInfoDictionaryVersion='6.0',
                 CFBundleVersion=BUILD,CFBundleShortVersionString=VERSION,MinimumOSVersion='26.0',
                 CFBundleSupportedPlatforms=['iPhoneOS'])
    with zipfile.ZipFile(src) as original:
        with original.open(ORIGIN+'Blender') as f,engine.open('wb') as g:
            shutil.copyfileobj(f,g,1024*1024)
        engine.chmod(0o755)
        binary.chmod(0o755)
        link(engine,kit)
        info=payload(plistlib.loads(original.read(ORIGIN+'Info.plist')),icon)
        out.parent.mkdir(exist_ok=True)
        with zipfile.ZipFile(out,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=6,allowZip64=True) as z:
            for item in original.infolist():
                if item.is_dir():
                    continue
                check(item.filename.startswith(ORIGIN),'unexpected root')
                name=item.filename[len(ORIGIN):]
                if name.startswith(('_CodeSignature/','AppIcon','Assets/lib/libOpenImageDenoise','Assets/lib/libosl','Frameworks/')) or name in ('Info.plist','Assets.car','Blender','embedded.mobileprovision'):
                    continue
                new=zipfile.ZipInfo(BASE+name)
                new.external_attr=item.external_attr
                new.compress_type=zipfile.ZIP_DEFLATED
                with original.open(item) as f,z.open(new,'w') as g:
                    shutil.copyfileobj(f,g,1024*1024)
            z.writestr(BASE+'Info.plist',info)
            z.write(engine,BASE+'Blender')
            z.write(binary,BASE+KIT)
            fw=kit/'runtime/llama.framework'
            check(digest(fw/'llama')==LLAMA_SHA,'unverified framework')
            for file in ['Info.plist','llama']:
                z.write(fw/file,BASE+'Frameworks/llama.framework/'+file)
            for license in ['Whisper-LICENSE.txt','llama-LICENSE.txt']:
                z.write(Path('Madar/Kit')/license,BASE+license)
            z.writestr(BASE+'Frameworks/MadarKit.framework/Info.plist',plistlib.dumps(kitinfo))
            for p in assets.rglob('*'):
                if p.is_file():
                    z.write(p,BASE+p.relative_to(assets).as_posix())
            for file,data in files():
                z.writestr(BASE+START+file,data)
            for item in ['Kora.blend','Kora.png','Models.json','Workflows.json','RuntimeModels.json','PrivacyInfo.xcprivacy']:
                z.write(Path('Madar/Resources')/item,BASE+item)
            z.write('docs/GPL-3.0.txt',BASE+'GPL-3.0.txt')
            z.write('COPYING',BASE+'COPYING')
            z.write('Madar/Kit/NOTICE.md',BASE+'NOTICE.md')
            z.write('Madar/Kit/Engine.json',BASE+'Engine.json')
    verify(out)

if __name__=='__main__':
    if sys.argv[1]=='--verify':
        verify(Path(sys.argv[2]))
    else:
        build(Path(sys.argv[1]),Path(sys.argv[2]))
