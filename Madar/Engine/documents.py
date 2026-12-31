import os
import shutil
from pathlib import Path
from uuid import uuid4

import bpy
from . import projects


_root = None

def bind(path, marker):
    """Foundation owns the guest container. Do not derive it from Python HOME."""
    global _root
    base = Path(path)
    if not base.is_absolute() or base.name != 'Madar' or not isinstance(marker,str):
        raise ValueError('storage')
    from uuid import UUID
    if str(UUID(marker)).upper()!=marker or (_root and _root!=base):
        raise ValueError('storage')
    check=base/('.mount-'+marker)
    if check.is_symlink() or not check.is_file() or check.read_bytes()!=marker.encode():
        raise ValueError('storage')
    _root=base

def root():
    if _root is None:
        import sys
        if sys.platform=='ios':
            raise ValueError('storage')
        return Path.home() / "Documents" / "Madar"
    return _root


def inside(folder, name):
    base = root() / folder
    path = base / projects.validate_name(name)
    # Only traverse our owned subtree. Strictly resolving every ancestor of the
    # app's container can require permissions on the host that the guest lacks.
    if base.is_symlink():
        raise ValueError("outside")
    item=base
    for part in path.relative_to(base).parts:
        item=item/part
        if item.is_symlink():
            raise ValueError("outside")
    import stat
    if not stat.S_ISREG(path.stat().st_mode):
        raise ValueError("invalid")
    return path


def import_copy(name, stopped=lambda: False, progress=lambda x,y: None):
    inbox = inside("Inbox", name)
    paths = projects.intake(inbox, root()/"Projects", stopped, progress)
    return [str(p.relative_to(root()/"Projects")) for p in paths]


def finished(result):
    if 'FINISHED' not in result:
        raise ValueError("unavailable")


def open_copy(name, size=None):
    path = inside("Projects", name)
    if size is not None and path.stat().st_size != size:
        raise ValueError('conflict')
    if path.suffix.lower() != ".blend" or projects.signature(path) != "candidate":
        raise ValueError("invalid")
    with path.open("rb") as stream:
        header=stream.read(17)
    if len(header)<17:
        raise ValueError("invalid")
    if header.startswith(b"BLENDER"):
        version=header.split(b"v")[-1] if header[7:8].isdigit() else header[9:12]
        if not version.isdigit() or int(version)>bpy.app.version[0]*100+bpy.app.version[1]:
            raise ValueError("newer")
    finished(bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False))
    return path


def identity(path):
    if not path:
        return None
    st=path.stat()
    return st.st_dev,st.st_ino,st.st_mtime_ns,st.st_size


def save_copy(current, title=None, recovery=False, expected=None):
    if bpy.data.version[:2] > bpy.app.version[:2]:
        raise ValueError("newer")
    directory = current.parent if current else root()/"Projects"/uuid4().hex
    directory.mkdir(parents=True, exist_ok=True)
    if title is not None:
        name = projects.validate_name(title)
        if len(name.parts) != 1 or title.startswith('.') or name.suffix.lower() != '.blend':
            raise ValueError("invalid")
        dest = directory / name
        if dest.exists():
            raise FileExistsError(title)
    else:
        dest = current or directory/"Madar.blend"
    if recovery:
        dest = dest.with_name("."+dest.name+".recovery.blend")
    if not directory.resolve().is_relative_to((root()/'Projects').resolve()):
        raise ValueError('outside')
    if dest.is_symlink():
        raise ValueError("outside")
    if shutil.disk_usage(directory).free < (64 << 20) + (current.stat().st_size if current else 0):
        raise OSError("space")
    tmp = directory / (".write-"+uuid4().hex+".blend")
    try:
        finished(bpy.ops.wm.save_as_mainfile(filepath=str(tmp), copy=True, relative_remap=True,
                                             check_existing=False, compress=False))
        with tmp.open("rb") as f:
            if not f.read(7) == b'BLENDER' or tmp.stat().st_size < 128:
                raise ValueError("incomplete")
            os.fsync(f.fileno())
        if not recovery:
            if current==dest and identity(current)!=expected:
                raise ValueError("conflict")
            if current!=dest and dest.exists():
                raise FileExistsError(dest.name)
        if dest.exists() and not recovery:
            backup = dest.with_name("."+dest.name+".previous.blend")
            link = directory / (".link-"+uuid4().hex)
            try:
                os.link(dest, link)
                os.replace(link, backup)
            finally:
                link.unlink(missing_ok=True)
        if not recovery and dest!=current:
            os.link(tmp,dest)
        else:
            os.replace(tmp, dest)
    finally:
        tmp.unlink(missing_ok=True)
    return dest
