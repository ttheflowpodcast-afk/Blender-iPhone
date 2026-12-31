"""Validate Madar identity, device platform, runtime, UI assets and excluded payloads."""
from pathlib import Path, PurePosixPath
import plistlib, sys, zipfile
import struct

def check(ok, message):
    if not ok:
        raise ValueError(message)


def device(stream):
    magic, cpu, _, kind, count, length, _, _ = struct.unpack('<8I', stream.read(32))
    check((magic, cpu, kind) == (0xfeedfacf, 0x0100000c, 2), 'Expected an arm64 Mach-O executable')
    check(0 < count <= 65536 and 0 < length <= 16 * 1024 * 1024, 'Invalid load command table')
    header = stream.read(length)
    check(len(header) == length, 'Truncated executable')
    pos, platforms = 0, []
    for _ in range(count):
        cmd, size = struct.unpack_from('<II', header, pos)
        check(size >= 8 and pos + size <= length, 'Invalid Mach-O command')
        if cmd == 0x32:
            check(size >= 24, 'Invalid LC_BUILD_VERSION')
            platforms.append(struct.unpack_from('<I', header, pos + 8)[0])
        pos += size
    check(pos == length and platforms == [2], 'Expected iOS device, not simulator or macOS')

def audit(path):
    base='Payload/Madar.app/'
    with zipfile.ZipFile(path) as z:
        check(z.testzip() is None,'invalid CRC')
        check(len(z.filelist)==len(set(z.namelist())),'duplicate member')
        for n in z.namelist():
            check(n=='Payload/' or (n.startswith(base) and '..' not in PurePosixPath(n).parts),'unsafe path')
            # Core ML is a system framework. Only the small, audited catalog ships.
            check(not any(part.endswith(('.mlmodel','.mlpackage','.safetensors','.onnx','.pt',
                  '.mlmodelc','.tflite','.gguf','.mlpackage.zip')) or part=='weight.bin'
                  for part in PurePosixPath(n.lower()).parts),'embedded model weights')
            check(not any(k in n.lower() for k in ['comfyui','/references/','/phone_studio/','orbit.framework','libopenimagedenoise','/assistant/']),'unexpected runtime')
        info=plistlib.loads(z.read(base+'Info.plist'))
        check(info['CFBundleIdentifier']=='org.madar.editor' and info['CFBundleDisplayName']=='Madar','identity')
        check(info['UIDeviceFamily']==[1] and info['MinimumOSVersion'].startswith('26.'),'target')
        with z.open(base+info['CFBundleExecutable']) as f:
            device(f)
        for asset in ['Models.json','RuntimeModels.json','Workflows.json','PrivacyInfo.xcprivacy']:
            check(z.read(base+asset)==(Path(__file__).resolve().parents[1]/'Resources'/asset).read_bytes(),asset)
        for name in ['Kora.blend','Kora.png','ar.lproj/Localizable.strings','Assets/5.2/scripts/startup/madar/runtime.py',
                     'Assets/5.2/python/lib/python3.11/encodings/__init__.py','Assets/5.2/datafiles/startup.blend']:
            check(z.getinfo(base+name).file_size>0,name)
        print('MADAR_DEVICE_PACKAGE_PASS')

if __name__=='__main__':
    audit(sys.argv[1])
