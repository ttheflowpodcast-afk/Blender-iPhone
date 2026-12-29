"""Apply only to a disposable checkout at the official Blender release commit."""
from pathlib import Path
import hashlib
import json
import platform
import plistlib
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SHA = "6dba84d904e6d8ed72ba6c96396bd0417bf821b5"
PATCH = ROOT / "port/Blender-5.3.1-ios.patch"


def configure_apple_dependency_downloads(source):
    """Avoid fetching Intel-only source archives on Apple; retain all build targets."""
    cmake = source / "build_files/build_environment/cmake"
    download = cmake / "download.cmake"
    data = download.read_text()
    # These sources are consumed only by the non-Apple IGC/oneAPI targets in
    # the locked build_environment/CMakeLists.txt. Ordinary LLVM and the
    # unrelated shader/Vulkan SPIR-V archives remain unchanged.
    for dependency in (
        "LEVEL_ZERO", "DPCPP", "VCINTRINSICS", "OPENCLHEADERS", "ICDLOADER",
        "EMHASH", "DPCPP_SPIRV_HEADERS", "UNIFIED_MEMORY_FRAMEWORK",
        "PARALLEL_HASHMAP", "HWLOC", "IGC", "IGC_LLVM", "IGC_OPENCL_CLANG",
        "IGC_VCINTRINSICS", "IGC_SPIRV_HEADERS", "IGC_SPIRV_TOOLS",
        "IGC_SPIRV_TRANSLATOR", "GMMLIB", "OCLOC",
    ):
        line = f"download_source({dependency})\n"
        if data.count(line) != 1:
            raise ValueError(f"Unexpected download recipe for {dependency}")
        data = data.replace(line, f"if(NOT APPLE)\n  {line}endif()\n")
    download.write_text(data)

    # Host and iOS builds can use the same version-locked source archives.
    # Only the archives are shared, never the platform binaries or build caches.
    options = cmake / "options.cmake"
    data = options.read_text()
    anchor = 'file(TO_CMAKE_PATH ${PACKAGE_DIR} PACKAGE_DIR)'
    if data.count(anchor) != 1:
        raise ValueError("Unexpected package directory recipe")
    data = data.replace(anchor, '''if(APPLE AND DEFINED ENV{BLENDER_SHARED_PACKAGE_DIR})
  set(PACKAGE_DIR "$ENV{BLENDER_SHARED_PACKAGE_DIR}" CACHE PATH "Shared source archive directory" FORCE)
  set(FORCE_CHECK_HASH ON CACHE BOOL "Validate every cached source archive" FORCE)
  file(MAKE_DIRECTORY "${PACKAGE_DIR}")
endif()
''' + anchor)
    options.write_text(data)


def configure_intel_host(source):
    """Keep the target arm64. Only Mac tools are built and executed on x86_64."""
    def replace(path, old, new, expected=1):
        text = path.read_text()
        if text.count(old) != expected:
            raise ValueError(f"Unexpected host tool recipe in {path}: {old}")
        path.write_text(text.replace(old, new))

    cmake = source / "build_files/build_environment/cmake"
    for recipe, count in {"brotli": 1, "ispc": 2, "llvm": 5, "numpy": 1,
                          "openimagedenoise": 1, "options": 3, "python": 2}.items():
        replace(cmake / (recipe + ".cmake"),
                "${CMAKE_DEPS_CROSSCOMPILE_BUILDDIR}/deps_arm64/",
                "${CMAKE_DEPS_CROSSCOMPILE_BUILDDIR}/deps_x64/", count)
    replace(source / "build_files/cmake/platform/platform_apple.cmake",
            "${CMAKE_SOURCE_DIR}/lib/macos_arm64", "${CMAKE_SOURCE_DIR}/lib/macos_x64")
    replace(cmake / "options.cmake",
            "set(PLATFORM_BUILD_TARGET --build=aarch64-apple-darwin20.0.0)\n",
            "set(PLATFORM_BUILD_TARGET --build=x86_64-apple-darwin20.0.0)\n")
    # Intel Homebrew installs its tools under /usr/local even when the
    # device's BLENDER_PLATFORM_ARM setting is true.
    replace(cmake / "ispc.cmake", "/opt/homebrew/opt/", "/usr/local/opt/", 2)
    replace(cmake / "osl.cmake", "/opt/homebrew/opt/", "/usr/local/opt/")
    replace(cmake / "ispc.cmake", "-DARM_ENABLED=Off\n    )\n  endif()\nelseif(UNIX)",
            "-DARM_ENABLED=On\n    )\n  endif()\nelseif(UNIX)")
    # The Mac-built clang and ISPC must be able to emit AArch64 code.
    replace(cmake / "llvm.cmake", "set(LLVM_TARGETS X86)",
            "set(LLVM_TARGETS X86$<SEMICOLON>AArch64$<SEMICOLON>ARM)")


def enable_staged_llvm(source):
    """Only reuse the LLVM installation supplied by the preceding verified job."""
    recipe = source / "build_files/build_environment/cmake/llvm.cmake"
    text = recipe.read_text()
    begin = "ExternalProject_Add(external_llvm\n"
    end = "  INSTALL_DIR ${LIBDIR}/llvm\n)"
    if text.count(begin) != 1 or text.count(end) != 1:
        raise ValueError("Unexpected LLVM external project")
    text = text.replace(begin, '''if(APPLE AND DEFINED ENV{STUDIO_VERIFIED_LLVM})
  if(NOT "$ENV{STUDIO_VERIFIED_LLVM}" STREQUAL "${LIBDIR}/llvm" OR
     NOT EXISTS "${LIBDIR}/llvm/lib/libLLVMCore.a")
    message(FATAL_ERROR "Incorrect LLVM stage for ${LIBDIR}")
  endif()
  add_custom_target(external_llvm)
else()
''' + begin)
    recipe.write_text(text.replace(end, end + "\nendif()"))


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
    configure_apple_dependency_downloads(source)
    enable_staged_llvm(source)
    if sys.platform == "darwin" and platform.machine() == "x86_64":
        configure_intel_host(source)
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
