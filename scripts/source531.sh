#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Never patch the reference checkout. Reuse a prepared tree only for identical source inputs.
src="$PWD/vendor/phone531"
case "$(uname -m)" in
    arm64) host=arm64 ;;
    x86_64) host=x64 ;;
    *) echo "Unsupported host architecture" >&2; exit 69 ;;
esac
stamp="$host-$(cat scripts/prepare531.py port/Blender-5.3.1-ios.patch blender.lock.json studio/*.py native/* iPhone/Resources/Icon60* | shasum -a 256)"
if [[ ! -e "$src/.studio-stamp" ]]; then
    git lfs version
    bash scripts/fetch.sh stable
    git -C vendor/stable worktree add --detach "$src" 6dba84d904e6d8ed72ba6c96396bd0417bf821b5
    git -C "$src" lfs pull
    if grep -aq '^version https://git-lfs' "$src/release/datafiles/startup.blend"; then
        echo 'Git LFS startup scene not materialized' >&2
        exit 1
    fi
    python3 scripts/prepare531.py "$src"
    echo "$stamp" > "$src/.studio-stamp"
fi
test "$(git -C "$src" rev-parse HEAD)" = 6dba84d904e6d8ed72ba6c96396bd0417bf821b5
test "$(cat "$src/.studio-stamp")" = "$stamp" || { echo 'Input changed. Preserve the old worktree and prepare a clean one.' >&2; exit 1; }
case "${1:-}" in
  deps|host-deps|ios-deps|host-llvm|ios-llvm)
    test "$(uname -s)" = Darwin
    xcrun --sdk iphoneos --show-sdk-version
    # Share only locked, hash-verified source archives between host and iOS builds.
    export BLENDER_SHARED_PACKAGE_DIR="$PWD/vendor/package-cache"
    mkdir -p "$BLENDER_SHARED_PACKAGE_DIR"
    bash scripts/fetch-gmp.sh "$BLENDER_SHARED_PACKAGE_DIR"
    # Host Python, Meson, etc. are needed by the device dependency recipes.
    if [[ $1 == host-llvm ]]; then
        make -C "$src" deps DEPS_TARGET=external_llvm
        exit 0
    fi
    if [[ $1 == deps || $1 == host-deps ]]; then make -C "$src" deps; fi
    # Override the Darwin CPU default in GNUmakefile for the device build.
    test -x "$src/lib/macos_${host}/python/bin/python3.13"
    if [[ $1 == host-deps ]]; then exit 0; fi
    if [[ $1 == ios-llvm ]]; then
        make -C "$src" deps ios DEPS_TARGET=external_llvm CPU=arm64 CROSSCOMPILE_DEPS_INSTALL_DIR="$src/lib/macos_${host}"
        exit 0
    fi
    make -C "$src" deps ios CPU=arm64 CROSSCOMPILE_DEPS_INSTALL_DIR="$src/lib/macos_${host}"
    test -f "$src/lib/ios_arm64/python/include/python3.13/Python.h"
    test -f "$src/lib/ios_arm64/python/lib/libpython3.13.a"
    xcrun lipo "$src/lib/ios_arm64/python/lib/libpython3.13.a" -verify_arch arm64
    ;;
  "") ;;
  *) echo "Unknown dependency stage: $1" >&2; exit 2 ;;
esac
