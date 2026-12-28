"""Validate a thin arm64 device binary and its matching Blender runtime before delivery."""
import plistlib
import struct
import sys
import zipfile
from pathlib import PurePosixPath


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


def verify(path):
    base = 'Payload/Blender.app/'
    with zipfile.ZipFile(path) as archive:
        check(archive.testzip() is None, 'Corrupt archive')
        names = set(archive.namelist())
        check(len(names) == len(archive.filelist), 'Duplicate archive members')
        for name in names:
            check((name == 'Payload/' or name.startswith(base)) and '..' not in PurePosixPath(name).parts, 'Unexpected path')
        meta = plistlib.loads(archive.read(base+'Info.plist'))
        check(meta['CFBundleIdentifier'] == 'org.localstudio.iphone', 'Wrong bundle ID')
        check(meta['CFBundleExecutable'] == 'Blender' and meta['CFBundlePackageType'] == 'APPL', 'Wrong bundle type')
        check(meta['CFBundleShortVersionString'].startswith('5.2'), 'Unexpected engine version')
        check(meta['UIDeviceFamily'] == [1] and 'iPhoneOS' in meta['CFBundleSupportedPlatforms'], 'Wrong target')
        check(meta['MinimumOSVersion'].split('.')[0] == '26', 'Unexpected iOS version')
        check(meta.get('NSCameraUsageDescription') and meta.get('NSMotionUsageDescription'), 'Missing usage strings')
        check(archive.getinfo(base+'Blender').external_attr >> 16 & 0o111, 'Binary is not executable')
        with archive.open(base+'Blender') as stream:
            device(stream)
        root = base+'Assets/5.2/'
        for suffix in ('scripts/startup/phone_studio/__init__.py','scripts/startup/phone_studio/runtime.py',
                       'scripts/startup/phone_studio/actions.py','scripts/startup/phone_studio/motion.py',
                       'scripts/startup/phone_studio/projects.py','scripts/startup/bl_ui/__init__.py',
                       'scripts/modules/bpy/__init__.py','python/lib/python3.11/encodings/__init__.py',
                       'datafiles/colormanagement/config.ocio','scripts/addons_core/cycles/__init__.py'):
            check(archive.getinfo(root+suffix).file_size > 0, 'Missing '+suffix)
        check(any(n.startswith(root+'datafiles/fonts/') and not n.endswith('/') for n in names), 'Fonts absent')
        print(meta['CFBundleIdentifier'], meta['CFBundleShortVersionString'], 'arm64 iPhoneOS', len(names), 'entries')


if __name__ == '__main__':
    verify(sys.argv[1])
