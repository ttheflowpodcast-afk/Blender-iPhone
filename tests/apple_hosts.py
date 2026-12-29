"""Exercise the real dependency recipes without requiring an Apple SDK."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from scripts.prepare531 import configure_intel_host


def check_paths(source, host):
    mac = source / "lib" / f"macos_{host}"
    recipes = source / "build_files/build_environment/cmake"
    for recipe in ("llvm", "ispc", "options", "numpy", "python", "brotli", "openimagedenoise"):
        contents = (recipes / f"{recipe}.cmake").read_text()
        assert f"${{CMAKE_DEPS_CROSSCOMPILE_BUILDDIR}}/deps_{host}/" in contents, recipe
    assert "_sysconfigdata__darwin_arm64-" in (recipes / "python.cmake").read_text()
    platform = source / "build_files/cmake/platform"
    assert f"/lib/macos_{host}" in (platform / "platform_apple.cmake").read_text()
    assert 'set(CMAKE_OSX_ARCHITECTURES "arm64"' in (platform / "platform_apple_xcode.cmake").read_text()
    plan = subprocess.check_output(
        ["make", "-n", "deps", "ios", "CPU=arm64", "OS_NCASE_CROSSCOMPILE=darwin",
         f"CROSSCOMPILE_DEPS_INSTALL_DIR={mac}"], cwd=source, text=True)
    for flag in ("-DAPPLE_TARGET_DEVICE=ios", f"-DHARVEST_TARGET={source}/lib/ios_arm64",
                 f"-DCMAKE_DEPS_CROSSCOMPILE_INSTALLDIR={mac}", "/build_ios/deps_arm64"):
        assert flag in plan, flag
    print(f"Mac {host} -> iPhone arm64 dependency plan passed")


with tempfile.TemporaryDirectory() as work:
    original = Path(sys.argv[1])
    tree = Path(work).resolve()
    shutil.copy2(original / "GNUmakefile", tree)
    shutil.copytree(original / "build_files", tree / "build_files", symlinks=True)
    check_paths(tree, "arm64")
    configure_intel_host(tree)
    check_paths(tree, "x64")
