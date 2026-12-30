"""Project intake. No bpy, no extraction into an existing tree."""
from contextlib import ExitStack
import os
import shutil
import stat
import tempfile
import unicodedata
import uuid
import zipfile
from pathlib import Path

MAX_FILES, MAX_BYTES, MAX_RATIO = 4096, 2 << 30, 250
CHUNK = 1 << 18

def validate_name(raw):
    parts = raw.removesuffix('/').split('/')
    if len(parts) > 64 or any(p in ('', '.', '..') or '\\' in p or ':' in p
            or len(p.encode()) > 255 or any(ord(c) < 32 for c in p) for p in parts):
        raise ValueError("Unsafe project path")
    return Path(*parts)

def signature(path):
    with path.open('rb') as f:
        prefix = f.read(12)
    if prefix[:4] in (b'PK\x03\x04', b'PK\x05\x06'):
        return 'zip'
    if prefix.startswith((b'BLENDER', b'\x1f\x8b', b'\x28\xb5\x2f\xfd')):
        return 'candidate'
    return 'asset'

def inspect(z):
    seen, names, total = set(), [], 0
    if len(z.filelist) > MAX_FILES:
        raise ValueError('Too many items')
    for item in z.infolist():
        name = validate_name(item.orig_filename)
        key = unicodedata.normalize('NFC', str(name)).casefold()
        mode = stat.S_IFMT(item.external_attr >> 16)
        if key in seen or mode not in (0, stat.S_IFREG, stat.S_IFDIR):
            raise ValueError('Link or duplicate')
        seen.add(key)
        total += item.file_size
        if item.flag_bits & 1 or item.compress_type not in (0, 8):
            raise ValueError('Encrypted or unsupported ZIP')
        if total > MAX_BYTES or item.file_size > MAX_RATIO * max(1, item.compress_size):
            raise ValueError('Archive limit')
        if not item.is_dir():
            if name.suffix.lower() in ('.zip','.rar','.7z','.tar','.tgz','.py','.pyc','.so','.dylib','.exe'):
                raise ValueError('Nested archive or executable')
            names.append((item, name))
    return names, total

def intake(source, library, cancel=lambda: False, progress=lambda done,total: None):
    library.mkdir(parents=True,exist_ok=True)
    if source.stat().st_size > MAX_BYTES:
        raise ValueError('Input too large')
    work = Path(tempfile.mkdtemp(prefix='.import-', dir=library))
    destination = library / uuid.uuid4().hex
    try:
        with ExitStack() as stack:
            if signature(source) == 'zip':
                archive = stack.enter_context(zipfile.ZipFile(source))
                entries, total = inspect(archive)
            elif source.suffix.lower() == '.blend' and signature(source) == 'candidate':
                entries, total = [(None,validate_name(source.name))],source.stat().st_size
            else:
                raise ValueError('Expected ZIP or Blender project')
            if total + (64 << 20) > shutil.disk_usage(library).free:
                raise OSError('Insufficient free space')
            done, projects = 0, []
            for item,name in entries:
                target = work/name
                target.parent.mkdir(parents=True,exist_ok=True)
                with (archive.open(item) if item else source.open('rb')) as src, target.open('xb') as dst:
                    while True:
                        if cancel():
                            raise InterruptedError('Cancelled')
                        block = src.read(CHUNK)
                        if not block:
                            break
                        done += len(block)
                        if done > min(total,MAX_BYTES):
                            raise ValueError('Actual size exceeds limit')
                        dst.write(block)
                        progress(done,total)
                kind = signature(target)
                if kind == 'zip':
                    raise ValueError('Nested ZIP')
                if name.suffix.lower() == '.blend':
                    if kind != 'candidate':
                        raise ValueError('Invalid blend header')
                    projects.append(name)
            if done != total or not projects:
                raise ValueError('Incomplete or empty project')
        if cancel():
            raise InterruptedError('Cancelled')
        work.rename(destination)
        return [destination/path for path in projects]
    finally:
        if work.exists():
            shutil.rmtree(work)

def export_tree(root, output):
    root = root.resolve(strict=True)
    if output.resolve().is_relative_to(root):
        raise ValueError('Destination inside project')
    files = []
    for p in root.rglob('*'):
        if p.is_symlink():
            raise ValueError('Links cannot be exported')
        if any(part.startswith(".") for part in p.relative_to(root).parts):
            continue
        if p.is_file() and not p.name.endswith(('.blend1','.blend2')):
            files.append(p)
    if output.exists():
        raise FileExistsError(output.name)
    with tempfile.TemporaryDirectory(dir=output.parent) as d:
        tmp = Path(d)/'export.zip'
        with zipfile.ZipFile(tmp, 'w', compression=zipfile.ZIP_STORED) as z:
            for file in files:
                z.write(file, file.relative_to(root))
        with zipfile.ZipFile(tmp) as z:
            inspect(z)
        os.link(tmp,output)
