#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Never patch the reference checkout. Reuse a prepared tree only for identical source inputs.
src="$PWD/vendor/phone531"
stamp=$(cat scripts/prepare531.py port/Blender-5.3.1-ios.patch blender.lock.json studio/*.py native/* iPhone/Resources/Icon60* | shasum -a 256)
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
if [[ "${1:-}" == deps ]]; then
    test "$(uname -sm)" = 'Darwin arm64'
    xcrun --sdk iphoneos --show-sdk-version
    # Share only locked, hash-verified source archives between host and iOS builds.
    export BLENDER_SHARED_PACKAGE_DIR="$PWD/vendor/package-cache"
    mkdir -p "$BLENDER_SHARED_PACKAGE_DIR"
    # Host Python, Meson, etc. are needed by the device dependency recipes.
    make -C "$src" deps
    make -C "$src" deps ios
    test -f "$src/lib/ios_arm64/python/include/python3.13/Python.h"
    test -f "$src/lib/ios_arm64/python/lib/libpython3.13.a"
    test -x "$src/lib/macos_arm64/python/bin/python3.13"
fi
