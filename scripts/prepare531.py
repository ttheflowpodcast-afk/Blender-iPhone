"""Apply only to a disposable checkout at the official Blender release commit."""
from pathlib import Path
import hashlib
import json
import plistlib
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SHA = "6dba84d904e6d8ed72ba6c96396bd0417bf821b5"
PATCH = ROOT / "port/Blender-5.3.1-ios.patch"


def prepare(source):
    def git(*args):
        return subprocess.check_output(["git", "-C", source, *args], text=True).strip()

    pin = json.loads((ROOT / "blender.lock.json").read_text())["stable"]
    if pin["sha"] != SHA or git("rev-parse", "HEAD") != SHA:
        raise ValueError("Expected upstream Blender v5.3.1")
    if git("status", "--porcelain", "--ignore-submodules=all"):
        raise ValueError("Use a clean disposable checkout")
    if (source / "lib/ios_arm64").exists():
        raise ValueError("Build fresh dependencies after applying the platform patch")
    for flags in (["--check"], []):
        git("apply", "--whitespace=nowarn", "--index", *flags, str(PATCH))
    if "security find-identity" in (source / "source/creator/CMakeLists.txt").read_text():
        raise ValueError("Unexpected automatic signing in the unsigned build")
    for src, dst in (("native", "phone/native"), ("studio", "scripts/startup/phone_studio")):
        shutil.copytree(ROOT / src, source / dst, ignore=shutil.ignore_patterns("__pycache__"))
    assets = source / "release/ios/Blender.app/Assets"
    assets.mkdir(exist_ok=True)
    for icon in ("Icon60@2x.png", "Icon60@3x.png"):
        shutil.copyfile(ROOT / "iPhone/Resources" / icon, assets / icon)
    info = plistlib.loads((assets.parent / "Info.plist").read_bytes())
    if info["CFBundleShortVersionString"] != "5.3.1":
        raise ValueError("Incorrect bundle version")
    for name in ("source/blender/blenkernel/BKE_blender_version.h",
                 "build_files/build_environment/cmake/versions.cmake"):
        if git("diff", "HEAD", "--name-only", "--", name):
            raise ValueError(f"Unexpected change to {name}")
    print("Prepared Blender", SHA, "platform patch", hashlib.sha256(PATCH.read_bytes()).hexdigest())


if __name__ == "__main__":
    prepare(Path(sys.argv[1]).resolve())
